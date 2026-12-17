# Exceptional-input convolution allocations

Bounded follow-up to C1 in `origin/project-planning:plans/work-packages.md`,
based on feature commit `4abe991`. The previous finite capture and all public
code are unchanged. This trial imports the real public and forced eager
evaluations from [trial.mojo](../trial.mojo), and the gate, controls and
[counter.c](../allocation-counts/counter.c) from the existing allocation trial.

## Observed result

Apple M4 arm64, macOS 27.2.1, Mojo 1.1.0 (8189361e), FP contraction disabled,
default optimization level 3. Every counted cell was constant across cold-first
and warmed scopes, three fresh processes each, three evaluations per process.

| Signal × width | Forced eager events | Public, no NaN output | Public, NaN output | NaN public minus eager |
| --- | ---: | ---: | ---: | --- |
| 32 × 3 | 254 | 1 | 255 | 1 event, 240 requested bytes |
| 8,192 × 15 | 73,682 | 1 | 73,683 | 1 event, 65,424 requested bytes |

The extra requested bytes equal one complete output payload. Early and late
NaNs have the same allocation overhead, although the late case reaches the
last output before the NaN test can trigger; no latency overhead was measured.
Eager requested bytes are 24,024 / 10,937,784, matching the previous finite
capture. Public requests 240 / 65,424 bytes without fallback and
24,264 / 11,003,208 bytes with fallback.
The allocation deltas, activated/disabled controls and inspected dispatch in
`src/mojj/_window_product.mojo` support the eager-fallback interpretation.
Allocation sites and eager entry were not traced. Output values alone cannot
identify the route: the unmodified direct loop also matched eager bitwise on
every tested output, including competing payloads.

Discriminating fixtures (each at both shapes):

- Original finite fractions, plus a unit finite control, retain the one-event
  public path. Finite inputs and output arithmetic are exactly representable
  for the original finite fixture.
- Single quiet NaNs at signal index 0 / `n−1` first appear at output 0 / the
  last output (29 or 8,177). Observed payloads are `0x7ff8000000000123` /
  `0xfff8000000000456`. Both incur the same eager-plus-one allocation count.
- Competing positive/negative quiet NaNs first produce the negative payload
  `0xfff8000000000456` here. A signaling input `0x7ff0000000000789` is returned
  quiet as `0x7ff8000000000789`. Public agrees bitwise with actual eager.
- Separate +∞ / −∞ at opposite signal edges, with positive unit weights, yield
  one output of each infinity sign and **no** NaN: public remains one event.
- Entirely finite inputs causing product overflow or sum overflow yield +∞
  without NaN and remain one event. Opposite-sign overflowing products cause
  NaN at the first / last output and incur eager plus one. `∞×0` also incurs
  eager plus one; invalid-operation NaNs were `0x7ff8000000000000` on this host.
- A negative-zero signal with one middle +0 and positive weights preserves
  27 / 8,163 negative-zero outputs, with the other 3 / 15 outputs positive
  zero. Both signs match independent bits and actual eager; public stays one
  event.

All 1,872 evaluation scopes and 27 controls passed, with zero allocator failures.
There were 7,682,688 elementwise eager bit comparisons, 7,682,112 independent
bit comparisons and 576 independent quiet-NaN classification checks. Both
targeted existing optimizer/kernel suites passed; their existing unreachable
code warnings are retained in the build log. Confidence is high for these
scoped runtime-boundary counts. A failed positive control, changed runtime or
allocations bypassing the interposed symbol would change that assessment.

## Reproduce

From the checkout root, using the pinned Pixi environment and Xcode tools:

```sh
pixi run --locked python3 tests/perf/convolution/fused/exceptional/run.py
```

For an independent capture that preserves the retained observations:

```sh
pixi run --locked python3 tests/perf/convolution/fused/exceptional/run.py --processes 3 --output tests/perf/convolution/fused/exceptional/results-repeat
```

Opt-in even-kernel-width shapes `(63, 4)`, `(257, 16)`, and `(1024, 64)` repeat the same
fixtures and controls as the default pair. The extended run requires an output
directory outside [results/](results/) to preserve the retained capture.

```sh
pixi run --locked python3 tests/perf/convolution/fused/exceptional/run.py \
  --extended-shapes --output tests/perf/convolution/fused/exceptional/results-your-capture
```

Add `--kernel-nans` to run three extra cases on each selected shape. This
option also requires a separate output directory and works independently of
`--extended-shapes`.

The runner uses only the Python standard library. It requires macOS arm64
because it reuses the existing Mach-O interposer. Its process-local binaries,
libraries and fixture streams are disposable; temporary files are removed on
success or failure. No privileged operation or parent environment change is
needed. The two targeted existing regression commands are also run and logged:

```sh
pixi run --locked mojo run --fp-mode contract=off -I src tests/test_optimizer.mojo
pixi run --locked mojo run --fp-mode contract=off -I src tests/test_numpy_kernels.mojo
```

## Measurement and expectations

[probe.mojo](probe.mojo) brackets only `run[PUBLIC]` or `run[EAGER]` with the
existing thread-local gate. Input decoding, ownership, optional warm-up,
actual eager reference, independent checks, direct-loop comparison, printing
and returned-output destruction are outside the counted scope. Temporary
allocations inside evaluation still count, even if freed before gate closure.
Decoded signal and kernel lists reserve their exact lengths, matching the
previous finite trial's input capacities rather than introducing spare capacity.
The counter records successful `KGEN_CompilerRT_AlignedAlloc` returns, requested
bytes and failures, **not** live blocks, OS/VM allocations or every `malloc`.

For each case, shape and implementation: three fresh processes per configuration,
three complete scoped evaluations per process. Configurations are counted with
one warm-up, counted with no warm-up, gate disabled, and a separately linked
build without interposition. Configuration order rotates between process rounds.
In no-warm-up processes only replicate 1 is the first path evaluation: eager
references run after each measured evaluation. Replicates alter a middle signal
element outside the scope; for the signed-zero fixture they move its +0 instead.

The empty, one-list and four-list controls are imported unchanged. Counted
controls must give 0, 1 and 4 successful events; both list controls request
512 bytes, distinguishing event counts from requested bytes. Disabled and
no-interposer controls must give zero. All measured outputs are checked fully,
including under these two instrumentation controls.

Every output's shape, dtype and **every Float64 bit pattern** are compared with
an actual eager evaluation. Independent Python code supplies a full expectation
vector using separately rounded products and right-associated additions. The
original finite fixture also has an exact integer numerator oracle. Non-NaNs
are checked bitwise, including both infinity signs and both zero signs. For a
single input NaN, the trial explicitly expects its sign and payload with the
quiet bit set. These payload/quieting checks are observations on this host,
not a claim about every platform. For competing NaNs or NaNs created by invalid
arithmetic, independent expectations require a quiet NaN without prescribing
its payload; the bitwise eager comparison still covers those elements.

The unmodified benchmark's scalar direct loop is also compared bitwise to eager
after the scope. Its mismatches, if any, are retained as a discriminating
control; it is neither a substitute eager oracle nor a measured implementation.

## Evidence and limits

- [summary.csv](results/summary.csv): same-shape eager/public event and requested
  byte counts, plus their deltas.
- [samples.csv](results/samples.csv): every retained scope, full-check counts,
  NaN/infinity/negative-zero counts, first NaN location and observed payloads,
  direct-loop mismatch counts and first mismatching bits.
- [controls.csv](results/controls.csv): empty, equal-byte positive, disabled and
  non-interposing controls.
- [metadata.json](results/metadata.json): status, UTC capture times, revision,
  source fingerprint, toolchain/host, runtime digest, symbol imports and cleanup.
- [build.log](results/build.log), [verification.txt](results/verification.txt):
  sanitized build/test commands and diagnostics; concise verification receipt.

Use the dataset only when metadata reports `passed`. The runner invalidates
previous receipts before replacing them and leaves a blocker on failure.
Other threads, alternate allocation entry points and runtime allocations below
the interposed boundary are outside coverage. No allocation sites are traced.
The retained capture covers two nonempty Float64 vector shapes with signal-side
NaNs. With `--extended-shapes`, three additional valid even-width pairs are measured
the same way. With `--kernel-nans`, every window contains a kernel NaN.
Other widths/layouts, empty/longer kernels
and non-Float64 dispatch are still not allocation-measured here.

### Extended shapes (`--extended-shapes`, disposable capture)

The extended runner used the same protocol on Apple M4 arm64, macOS 27.2.1,
Mojo 1.1.0 (8189361e), with library inputs at `37a1a49`. It passed all 4,680
evaluation scopes and 27 controls with zero allocator failures. Of the 65
summary rows, the 26 for the original shapes matched the retained
[summary.csv](results/summary.csv) exactly.

| Signal × width | Forced eager events | Public, no NaN output | Public, NaN output | NaN public minus eager (bytes) |
| --- | ---: | ---: | ---: | --- |
| 63 × 4 | 468 | 1 | 469 | 1 event, 480 (= 60 outputs × 8) |
| 257 × 16 | 2,238 | 1 | 2,239 | 1 event, 1,936 (= 242 × 8) |
| 1,024 × 64 | 10,643 | 1 | 10,644 | 1 event, 7,688 (= 961 × 8) |

Across the thirteen fixtures on each added shape, the public path used one
allocation whenever the output contained no NaN. Every output with a NaN
cost one allocation beyond eager evaluation, equal in size to the output
vector. The first NaN for late inputs appeared at indices 59, 241 and 960.
The signed-zero fixtures produced 56, 226 and 897 negative zeros respectively,
with positive zero elsewhere. No direct-loop bit mismatches were observed.

No latency, throughput, peak RSS, floating exception flags/traps, other host or
all-platform guarantee is measured here.

### Kernel NaNs (`--kernel-nans --extended-shapes`, disposable capture)

With library inputs at `dcfcc9e` on the same M4, all 5,760 evaluations and
27 controls passed. The 65 previous summary rows matched exactly. On all
15 additional case/shape pairs every output was NaN and public evaluation
requested one output buffer beyond eager. Neither the public path nor the
direct loop differed from eager on any output bit.

| Input | First output bits | Remaining outputs |
| --- | --- | --- |
| Quiet NaN at kernel index 0 | `0xfff8000000000456` | Same |
| Signaling NaN at the last kernel index | `0x7ff8000000000789` | Same, quiet bit set |
| Quiet NaNs at signal index 0 and the last kernel index | `0x7ff8000000000123` | `0xfff8000000000456` |

The last case places two NaNs in one product because convolution reverses
the kernel. The first output carried the signal payload on this host.
The independent check requires only a quiet NaN there. Every subsequent
window excludes signal index 0, so the kernel payload is checked exactly.
