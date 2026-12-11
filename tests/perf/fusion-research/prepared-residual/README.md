# Prepared residual pipeline: bounded A3 experiment

The installed caller still copies both inputs and materializes its three
matrix producers. On this M4, the explicit trial's median paired end-to-end
ratio was 5.08–13.34× on the four larger contiguous fixtures, versus 1.30× on
2 × 3. Small-call samples could reverse. Broadcast and NaN replay were slower
than the public path. This supports another lowering experiment, rather than
a public rule or portable crossover.

This experiment measures the next region boundary named in
`origin/project-planning:plans/operator-fusion.md` and `plans/work-packages.md`.
It changes no library code, optimizer rule, public ABI, toolchain, or dependency.
The caller is the existing
`python/tests/test_api.py::NumpyTests.test_prepared_unary_composition`:

```python
evaluate = jj.prepare(
    "numpy.sum axis 1 numpy.sqrt numpy.absolute A numpy.subtract offset"
)
evaluate(A=matrix, offset=offset)
```

## What actually executes

The control is this public callable from a newly built, installed wheel, with no
lowering disabled or forced. The loader from `../prepared-borrow/timing.py`
checks the loaded native library's location. The original caller test runs
outside the checkout with `-I`; the installed Python files are also checked
against the build snapshot. Source, wheel, installed-library and trial-library
hashes are in [metadata](results/metadata.json).

Its bound program is `[17, 0, 17, 1, 25, 32, 5, 32, 4, 21, 3]`: load `A`,
load `offset`, subtract, absolute, sqrt, sum on axis 1. There is no axis-region
marker. In the current binding, `_lower_axis_reduction` only accepts addition
and/or same-axis difference before a reduction. In `array_runtime.run_array`,
each `NAME` calls `ArrayView.noun()` and copies its input to an owned noun.
Subtraction, absolute and sqrt each materialize a result; the reduction then
uses the existing pairwise sum. The native output stays alive until `_output`
copies it to an owned NumPy array and the binding releases the noun. NumPy
handles validation/layout and returned storage, rather than evaluating this
arithmetic expression.

[trial.mojo](trial.mojo) supplies a specialization for exactly this sentence.
Its trusted Python adapter supplies the original program; the trial entry is
not a general bytecode interpreter. It borrows the two normalized inputs and
feeds `sqrt(abs(A[row, column] - offset[column]))` to
`_source_axis_sum(..., inner=1)`. It reuses the public `Sqrt` and `_Absolute`
scalar kernels and the existing pairwise consumer, including the initial
`0.0 +` and positive-zero empty sum. No arithmetic identity, reassociation,
alternate reduction order, or approximate sqrt is introduced.

The fused domain is native Float64 `A` of rank two and `offset` of rank one
with length exactly `A.shape[1]`, including empty shapes. The *installed
binding's own code* performs keyword, ndarray, dtype, endian, rank, alignment
and layout checks for both methods. The trial adapter clones that function's
globals only to change its native entry; the public callable is unchanged.
Strided/unaligned inputs undergo the same `np.require` conversion. Both native
descriptors are validated before domain selection, even for zero output rows.
Outputs use the existing noun/`ArrayResult` ownership protocol and the same
Python output copy and finally-release code.

Other valid broadcasts request eager replay through the **installed** wheel
with the original program and normalized descriptors: scalar, length-one,
row, column and matrix offsets, and broadcasts that make a lower-rank `A`
into a matrix. Errors outside this domain also reach the ordinary evaluator.
Any NaN in a fused result requests installed eager replay to pin its exact
payload. The raw trial entry disables this guard for comparison; replay
therefore cannot conceal a raw numerical mismatch in the correctness record.

## Measurement boundaries

[experiment.py](experiment.py) retains actual adjacent pairs in
[samples.csv](results/samples.csv). Each of seven blocks per seed uses ABBA
or BAAB order with a seeded random starting method; each of its two pairs is
stored separately. Seeds are 4771 and 9323: 28 pairs per case/layer. Preparation,
full-output bit checks and fixture construction are outside the timers. Each
call returns a live result whose selected element enters an ordered checksum.
For the NaN replay timing only, that selected element avoids the NaN row;
whole outputs, including its payload, are checked before and after timing.
GC is disabled for the measurement phase and restored afterward.

| Layer | Included | Excluded |
| --- | --- | --- |
| End-to-end | Actual prepared call, validation, layout conversion, FFI, native evaluation/ownership, ndarray allocation/copy, release, reading one output | Preparation and fixture/oracle construction |
| Native call | Cached descriptors, ctypes call, native operand checks, arithmetic, owned output allocation, status check, reading one native value, release | Per-call Python input conversion/descriptors and returned ndarray allocation/copy |
| Kernel, owned inputs | Native repeat loop; eager arithmetic/materialized intermediates vs fused source/consumer plus NaN scan; owned noun output and checksum | Input noun copies, descriptors, Python, FFI and output ndarray copy |

The kernel control recompiles the same native eager expression from this
revision in the trial library. It is **not an extracted timing of the installed
wheel's kernel**. Its inputs are already owned; the fused side reads the same
normalized values by pointer. Both allocate and destroy their result. The
native timer surrounds the repeat loop; setup, input copies and a full-output
bit comparison between the two native controls precede it.
Only wall time is reported there. Calling-thread CPU and wall time are both
recorded for end-to-end and native calls, using identical boundaries within
each pair. The extra Python replay dispatcher is included in trial end-to-end
time; this is a specialized trial comparison, not a prediction of a future
general lowering's exact overhead.

[costs.csv](results/costs.csv) directly measures three components:
`python-input-boundary` (both validations, conversions and descriptors),
`python-output-copy` (from a retained native result), and `native-input-copies`
(both `ArrayView.noun()` calls inside a native repeat loop). Layout conversion
is repeated only in end-to-end and input-boundary measurements. Components
use warm data and do not add up mechanically to a whole-call time; no
kernel/copy estimate is obtained by subtracting unrelated medians.

The [allocation counts](results/allocations.csv) reuse the unchanged
`../prepared-borrow/count_mojo_allocs.c` interposer, in a separate process after
timing. They count aligned-allocation requests and requested bytes on the
calling Mojo thread. Python/NumPy allocation, frees, peak live memory and RSS
are outside that measure. The harness requires a nonzero count to detect an
inactive interposer.

## Results

Final run: December 11, 2026, 05:55:54–05:56:15 UTC; Apple M4 (10 CPUs),
macOS 27.2.1, CPython 3.13.11, NumPy 2.5.5, Mojo 1.1.0 (`8189361e`), FP
contraction disabled. Source is `7aaddf95e24b1830bc1f0c482f9f31d5568161d0`;
planning ref is `9d6b4c2195e03658f46d4a76bfb031f87573c15d`. Wheel SHA-256:
`f71face391553a2c0f9adce6460689ab0956b090bfc3809fee8bf9908bb65ceb`.

Times below are medians in microseconds per invocation. The end-to-end ratio
is the median of **actual pair ratios**, public/trial; it is not a ratio of
unpaired medians. There are 28 pairs in every populated cell, 616 pairs total.

| Input | End-to-end public / trial, µs | Paired ratio | Native call public / trial, µs | Owned-input kernel eager / fused, µs |
| --- | ---: | ---: | ---: | ---: |
| 2 × 3 | 8.305 / 6.387 | 1.30× | 4.465 / 2.512 | 1.210 / 0.077 |
| 53 × 137 | 50.538 / 9.981 | 5.08× | 43.997 / 5.103 | 37.055 / 2.449 |
| 257 × 513 | 715.092 / 53.498 | 13.34× | 677.649 / 46.140 | 658.500 / 44.938 |
| 1024 × 32 | 180.527 / 19.444 | 9.30× | 175.598 / 14.222 | 160.017 / 11.067 |
| 4 × 8193 | 178.397 / 18.086 | 9.87× | 172.991 / 13.506 | 154.805 / 10.537 |
| 53 × 137, strided inputs | 51.956 / 14.846 | 3.58× | 43.572 / 4.880 | 35.899 / 2.370 |
| 53 × 137, row-offset replay | 49.497 / 50.815 | 0.97× | 45.465 / 47.078 | — |
| 53 × 137, NaN replay | 48.646 / 52.320 | 0.93× | 43.642 / 47.705 | — |

The tiny end-to-end pair ratios span **0.76–1.37×**, so a faster median does
not establish a reliable tiny-call improvement. Larger contiguous seed-wise
median ratios agreed closely: 5.03/5.09×, 13.37/13.33×, 9.36/9.27× and
9.89/9.78×, respectively. Individual 53 × 137 pairs still ranged from
2.03–10.48×. End-to-end and native-call wall/thread-CPU ratios were usually
near one, but reached 1.63 in an individual sample. The machine was not
isolated or pinned: its 1/5/15-minute load averages changed from
5.35/4.28/5.11 to 5.40/4.31/5.12 during timing. Other work, core selection,
cache state and frequency remain limitations; thread CPU does not remove
those effects. Only this experiment's own measurements ran serially.

Direct component medians, also µs, with 14 measurements per cell:

| Input | Python input boundary | Python output copy | Native input noun copies |
| --- | ---: | ---: | ---: |
| 2 × 3 | 2.915 | 1.364 | 0.459 |
| 53 × 137 | 2.842 | 1.306 | 2.850 |
| 257 × 513 | 3.138 | 1.612 | 44.143 |
| 1024 × 32 | 2.744 | 1.491 | 10.864 |
| 4 × 8193 | 3.401 | 1.467 | 16.860 |
| 53 × 137, strided inputs | 7.589 | 1.256 | 2.778 |

Every admitted ordinary-input allocation fixture used 26 native requests
through the public path and five through the trial. For 257 × 513, requested
bytes fell from **4,225,896 to 2,224**; for 2 × 3, from 1,056 to 184. The
strided case has the same native counts as contiguous; its NumPy layout copy
is outside this counter. Row-offset replay used 28 requests / 234,736 bytes
public and 32 / 234,784 trial. NaN replay used 26 / 234,696 public and
30 / 235,152 trial. Replay therefore pays real extra work and allocation.

Confidence is high in the observed execution path and equivalence of these
fixtures. Relative timings on this host have moderate confidence given the
sample variation and contention. A conflicting payload fixture, an
uncontended rerun that reverses the comparisons, or another native host could
change the decision about a reusable implementation. The experiment supplies
no evidence about general lowering overhead or portable profitability.

## Correctness and limits

A second wheel build at `fdfaad6` reproduced the 96-case correctness record
and all 16 allocation rows byte for byte. All 98 build-source digests, three
experiment digests and two instrumentation digests matched the original run.
The replay used one block per seed and produced 88 pairs. The timing estimates
above use only the original 616 pairs. The retained build and verification
logs abbreviate workstation and temporary-directory paths. The archived CSVs
use LF line endings.

[checks.json](results/checks.json) records every fixture and the selected route.
All **96 cases passed**: 76 value fixtures (67 in the fused domain, nine
broadcast replays), 13 invalid-input/binding fixtures, five malformed native
descriptors and two ownership/error-release cases. Of the 67 admitted raw
comparisons, **none differed bitwise** from the installed wheel; none of the
76 value fixtures differed bitwise from NumPy either. The guarded trial
replayed the 37 admitted NaN-result fixtures as well as all nine unsupported
broadcasts. Thus NaN replay is a conservative payload contract, not a response
to a mismatch observed here. The unguarded control is not a proof for every
payload or compiler mode.

NumPy 2.5.5 independently supplies values, shape and dtype for finite inputs
and NaN locations; the actual installed Mojj output pins NaN payloads. Checks
compare Float64 bits, including signed zero, rather than relying on NaN-equal
or tolerance-only comparisons. All benchmark inputs receive the same
independent oracle check outside the timer.

Fixtures cover the existing test input; short rows and pairwise boundaries
through 8193 columns; random exponent-scaled finite values; subnormals,
overflow and infinities; positive/negative zero; conflicting positive/negative
quiet and signaling NaN payloads in the matrix alone, offset alone and both;
`Inf - Inf`; `(0, 0)`, `(0, 3)` and `(3, 0)` shapes; supported and replayed
broadcasts; strided, Fortran, unaligned, readonly and aliased inputs. Invalid
rank, axis, shape, dtype, endian and bindings must raise the same error and
message as the public callable. Direct descriptor checks reject null and
misaligned nonempty buffers, negative extents, count mismatch and invalid
rank even when `A` has no output rows. Ownership checks retain outputs after
input collection, mutate independent results, rebind changed inputs, and
verify release exactly once when Python output construction raises.

The test does not prove every NaN payload or broadcast, arbitrary forged
addresses, alternate rounding modes, floating-point exception flags, bounded
peak memory, or thread safety. The raw entry is diagnostic and is not offered
as a supported NaN contract. No sanitizer/leak detector ran. The finite-input
kernel timing does not measure replay. Full `pixi run test`, `demo`, and
`package-smoke` are skipped because this experiment changes no core code.
Linux, other CPUs and other compiler/FP modes are unverified. There is no
crossover threshold, optimizer rule or performance claim beyond these paired
M4 samples.

## Reproduce and clean up

Run from the repository root with an existing activated Mojo 1.1.0
(`8189361e`) environment and `uv`. The offline command requires cached
CPython 3.13, NumPy 2.5.5, setuptools and wheel, as on this machine. It adds no
project dependency. If using an existing Pixi environment only through PATH,
the runner supplies its `MODULAR_HOME` to child processes, without changing
the shell or environment files.

```sh
uv run --offline --isolated --no-project --python 3.13 --with numpy==2.5.5 \
  python -I tests/perf/fusion-research/prepared-residual/run.py \
  --output /tmp/prepared-residual-results --blocks 7
```

The runner copies build sources to a temporary directory, builds and installs
a fresh wheel there, compiles the trial with `--fp-mode contract=off`, runs
the original caller test and experiment serially, and runs the macOS
allocation interposer separately. A `TemporaryDirectory` cleans copied
sources, installed packages, wheel, binaries and build products on success or
failure. It writes only the selected result directory, which contains logs,
hashes, checks and measurements. Use a fresh output directory for each run;
the checked-in results are a single final run rather than merged attempts.
The interposer is macOS-only; on Linux its absence is reported explicitly.

The source snapshot and result hashes allow another reviewer to rebuild;
compiled binaries are intentionally not retained. No commits, pushes,
delegates or edits outside this experiment directory are part of this task.
