# Extracting a prepared residual region (A3)

This bounded experiment lowers the **real parser/binder output** for
`numpy.sum axis 1 numpy.sqrt numpy.absolute A numpy.subtract offset` to a
reusable region call. It changes no shared source or public API. It advances
the extraction/preparation/size questions left open by
[`prepared-residual`](../prepared-residual/README.md), rather than repeating
that experiment's call-time sweep.

## What is lowered

The unmodified `jj.prepare` calls `mojj_python_prepare` in
[`python/native.mojo`](../../../../python/native.mojo), which emits a stack
program through `array_runtime`. The unmodified Python
[`_arrays.bind`](../../../../python/src/mojj/_arrays.py) resolves source name
positions to operand-table slots. This sentence's bound program is:

```
NAME 0; NAME 1; SUBTRACT; SCIENTIFIC_UNARY absolute;
SCIENTIFIC_UNARY sqrt; SUM_AXIS (1 + 2)
[17, 0, 17, 1, 25, 32, 5, 32, 4, 21, 3]
```

[`lowering.py`](lowering.py) reads that actual callable's closure cells and
matches the entire bound program. Names are symbols in its operand table,
not the literal strings `A` and `offset`. Renamings, reversed symbol
spellings and a repeated name are exercised. The emitted four bytes are
`[region, left_slot, right_slot, encoded_axis]`; both axis `1` and `_1` (−1) can
use the row kernel after its rank-two guard. This is a single closed-region
description, not a new expression tree or a general optimizer.

[`bridge.mojo`](bridge.mojo) **reads those bytes**, selects the indicated
descriptors, and calls the existing `_run`/`_eligible` in
[`prepared-residual/trial.mojo`](../prepared-residual/trial.mojo). That kernel
uses the production scalar subtract/absolute/sqrt and `_source_axis_sum`
pairwise consumer. No new residual arithmetic loop is supplied here.
`programs.json` retains native parsed bytes (including source positions),
actual bound bytes, operand names and emitted bytes for every matching and
refused phrase. The native decoder also refuses damaged length, opcode,
slot and axis records.

The exact original program and callable closure remain available. A match
clones only the binding globals to change native dispatch, preserving the
production keyword/dtype/layout guards, normalized input owners, output copy
and finally-release code. A mismatch returns the **same original callable**.
Unsupported broadcasts/ranks/shapes and failed descriptor validation replay
the original program in the unmodified native interpreter. All nonfinite
inputs conservatively replay, including nonfinite offsets with zero result
rows; the prior kernel also replays NaN results. Finite subtraction overflow
is tested separately. This pre-scan is deliberate extra work, not a claim of
the previous trial's performance. The plan is a trusted internal product of
the matcher; it is not an exposed ABI for arbitrary callers/addresses.

## Evidence and measurement boundaries

On the Apple M4, the replay against revision `8c0b03b` passed **96 checks**.
Five phrases matched and nine near misses were refused. All 50 value fixtures
compared every output bit with the unmodified prepared callable. Each traced
call checked the bridge status and counted actual eager replays through the
wrapped callable. A separate native control reversed the descriptor table
and operand slots together and reproduced the original result. All 96 copied
build-source files retained their original hashes.

[`run.py`](run.py) copies the current source to a disposable directory,
compiles **only** the unmodified native binding, its existing CPython shim,
and the local bridge, serially. The control loads the exact unmodified
Python package files with that freshly compiled native library outside the
checkout. No wheel, library-wide test suite, dependency install into the
project, or changes to existing experiment files are required. The C shim
is loaded normally; the named scientific route does not evaluate through it.
Sources are hashed and checked unchanged after verification. Both native
builds use the pinned Mojo with `--fp-mode contract=off` and default `-O3`.

The retained files have distinct purposes:

| Artifact | What it establishes |
| --- | --- |
| [`results/checks.json`](results/checks.json) | Per-fixture routes, exact-value/error comparisons, guard and ownership outcomes |
| [`results/programs.json`](results/programs.json) | Actual parser/binder extraction, symbolic operands, matches and near misses |
| [`results/preparation.csv`](results/preparation.csv) | Raw preparation batches with nanoseconds per prepare, CPU time, repeats and order |
| [`results/code-size.txt`](results/code-size.txt) | Native file section sizes from the host's `size` tool |
| [`results/summary.json`](results/summary.json) | Preparation summary, byte counts and **prior** call-time context |
| [`results/metadata.json`](results/metadata.json) | Revision, source/binary/evidence hashes, versions, commands and cleanup |
| [`results/build.log`](results/build.log), [`results/verification.log`](results/verification.log) | Scoped build and verification record |

Value comparisons use the **actual unmodified prepared callable**, checking
shape, dtype and every Float64 bit (including NaN payloads and signed zeros).
NumPy independently checks shape/dtype, NaN locations and all non-NaN bits.
Fixtures include the original caller; tiny, tall, wide and larger matrices;
pairwise boundaries; zero rows and zero-length lanes; signed zeros,
subnormals, finite overflow, infinities and conflicting quiet/signaling NaNs;
ordinary/replayed broadcasts; layouts and aliased inputs; binding, dtype,
rank, shape and descriptor guards. One prepared callable is rebound across
fresh owners, in-place mutation, broadcast/nonfinite replay and back to the
finite route. Output independence and error-path release are checked.

Near misses include a different axis/reducer/dyad, missing/extra maps and a
computed operand. In particular, moving sqrt before absolute yields NaN
where the matched phrase is finite, and axis zero changes the output length.
These are behavior-changing cases, not merely unmatched spellings.

Preparation uses seven seeded ABBA/BAAB blocks of 100 preparations per
method/case, after warmup, with GC disabled and restored. Cases are matched,
renamed and an axis miss. `original` includes the actual native parser,
binding and callable creation; `prepare-and-lower` adds extraction, matching,
plan construction and binding adaptation. `lower-existing` measures just
those additions on an already-prepared callable. Timers exclude imports,
compilation, data fixtures and evaluation. Raw wall and thread CPU units are
**ns per preparation**, not per element. Added cost uses the median of seven
block differences, with each side averaged within its ABBA block. It is not
a cold-process or a profitability measurement.
Only nonlocal cells are read: CPython 3.13's `inspect.getclosurevars` also
disassembles the function to resolve globals, work this matcher does not need.

| Preparation case | Original, µs | Prepare + lower, µs | Lower existing, µs | Added per block, µs |
| --- | ---: | ---: | ---: | ---: |
| Matched sentence | 15.742 | 20.227 | 3.275 | 4.271 |
| Renamed symbols | 17.056 | 21.660 | 3.405 | 4.593 |
| Axis-zero refusal | 18.918 | 20.451 | 1.483 | 2.719 |

The first three columns are medians of individual batches; the last is the
median of **paired block differences**, so it need not equal the difference
of the preceding medians. Added matched cost ranged from 2.013 to 4.900 µs
across blocks. Host load was about 5.9 at the measurement boundary; timing
confidence is moderate, and these are not portable thresholds.

Program sizes are serialized bytes: **11 original + 4 emitted = 15 retained**
for this pattern, excluding operand names, Python objects/closures, native
descriptors and output storage. This is extra metadata, not bytecode
compression. Binary measurements are whole file bytes in `metadata.json`
and section bytes in `code-size.txt`. Baseline and bridge are separate loaded
images; neither their difference nor their sum is the size of an optimizer
rule. Imported exports/runtime dependencies may appear in the bridge image.
Source file bytes are also reported, distinct from machine code. No per-
phrase machine specialization is generated; renamed phrases share one bridge.

| Native artifact | File bytes | `__TEXT,__text` bytes |
| --- | ---: | ---: |
| Unmodified native binding | 805,816 | 620,740 |
| Additional bridge image (including reused kernel/helpers) | 44,704 | 11,268 |
| Existing CPython shim source, locally compiled | 51,792 | 2,028 |

The text column excludes constants, unwind information, segment padding,
link-edit tables and dynamically linked runtimes. The bridge figure includes
more than dispatch alone. It is the additional image loaded for the trial,
not an incremental size estimate for integrating a rule into core.

The contextual call timings are recomputed from the retained
[`prepared-residual/results/samples.csv`](../prepared-residual/results/samples.csv)
adjacent pairs. They belong to that **handwritten trial and earlier source
revision**, with its different dispatch/guard cost. They are not measured
times for this extractor and cannot establish its speedup or break-even.
No new evaluation-time sweep or allocation interposer is run.

## Decision and boundaries

Keep this as a research-only lowering, with high confidence in extraction and
the tested equivalences supported by the 96 passing checks. The production
representation supports a meaningful experiment; no substitute IR is
needed. A reusable operand-slot matcher plus the existing pairwise kernel is
enough for this one closed residual region. The public axis-region lowering
still accepts only its existing addition/difference patterns.

This does **not** justify a general optimizer or adopting this Python
reflection mechanism in core. It depends on private closure and registry
details, recognizes one exact operation chain, and supports only a matrix
with an exactly matching row-vector offset in its fast path. Rank-dependent
axis/broadcast generalization, nested region extraction, effects/exception
order beyond the tested guards, other FP modes/hosts, fenv flags, arbitrary
NaN payloads, threading and sanitizer/leak validation remain unresolved.
An exact-bit failure, changed production encoding, or a preparation/code-size
budget incompatible with the intended caller would change the decision.
Confidence in any performance extrapolation is low: the new dispatcher and
nonfinite pre-scan have **not** received an end-to-end timing experiment.

Full `pixi run test`, `demo` and `package-smoke` are intentionally skipped:
no core changes are made, and this task prohibits broad builds. There are no
commits, pushes, delegates, public optimizer rules or performance claims for
the new path.

## Reproduce

From the repository root, with the pinned Mojo 1.1.0 (`8189361e`) on PATH,
`uv`, a C compiler and `size`, run serially:

```sh
uv run --offline --isolated --no-project --python 3.13 --with numpy==2.5.5 \
  python -I tests/perf/fusion-research/residual-lowering/run.py \
  --output /tmp/residual-lowering-evidence
```

Use a fresh output directory. Offline execution requires cached CPython 3.13
and NumPy 2.5.5. For a PATH-only Pixi toolchain invocation, the runner supplies
its `MODULAR_HOME` to children. A `TemporaryDirectory` removes copied sources,
native images, shim and installed package on success or failure. Only the
selected evidence directory remains. The recorded run is on macOS/Apple M4;
the Linux build branch is unverified.
