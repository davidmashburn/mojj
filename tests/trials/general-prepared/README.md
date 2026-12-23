# P2: one prepared dyadic row filter

This is the bounded experiment requested by P2 of
`origin/project-planning:plans/work-packages.md`. It changes only this directory.
It does not extend the installed preparer, the language, or the public ABI.

The caller is invoice assembly: a host-owned billable mask selects whole aligned
sales rows, retaining row order and all three columns (`sale_id`, `units`,
`net_cents`). The fixture uses small, exactly representable Float64 integers;
it does not establish a general exact-money contract. For example:

```text
billable = [1, 0, 1, 0, 1]
sales = [[1001, 3, 1200],
         [1002, 2,  299],
         [1003, 1, -300],
         [1004, 0,  500],
         [1005, 4,   42]]
result = [[1001, 3, 1200], [1003, 1, -300], [1005, 4, 42]]
shape = (3, 3)
```

The compiled phrase is the existing `jj.Expr["#"].dyad(mask, sales)`.
`phrase.mojo` limits its caller contract to a rank-one zero/one mask and rank-two
sales. The existing copy verb checks alignment. Neither new words nor a Python
implementation of the filter are needed.

## Installed grammar boundary

`trial.py` imports a freshly built and installed local wheel using Python
`-I -S`, outside both the source tree and wheel build tree. NumPy is absent.
It runs installed `jj.prepare("square")` successfully, prepares the named
scientific control `sales numpy.add offset`, and attempts the desired sentences
`billable # sales` and `billable copy sales`. Both must fail at preparation.
Both report `unsupported scientific operation at byte 9`. The exact installed
diagnostics are retained in `results.json`.

A bare `jj.prepare("#")` is a supported **monadic tally**. The trial verifies
that it returns 3 for a three-element vector and rejects two positional inputs.
That monad does not expose the compiled dyadic row-filter meaning. The missing
contract is a reusable two-noun call with a shape-preserving, variable-length
rank-two result, beyond the pilot's named scientific operations.

## Smallest binding tried

`prepared.py` exposes only the fixture factory
`prepare_billable_rows(library)`. It binds an already-compiled dyad using
`ctypes.PyDLL`, retaining the GIL as the existing pilot does. It takes two
`Buffer(values, shape)` objects and returns a new `Buffer`. Values use existing
native Float64 conversion; shape is explicit so zero-length dimensions need
neither NumPy nor a new buffer protocol. This descriptor is trial scaffolding,
not a proposed public signature or syntax.

The boundary reuses installed `jj._prepare`, `_native.ArrayView`,
`_native.ArrayResult`, statuses and diagnostics. The compiled bridge reuses
`ArrayView.noun()`, result layout/data helpers, and the existing native release
routine. Its only new exports have fixture names. Building against the same
checkout and toolchain is required; there is no independent ABI compatibility
promise.

Each successful Python call includes:

1. Two Python-owned Float64 input snapshots, including materialization of strided
   buffers through the existing converter.
2. Two further copies into owned Mojo nouns using the pilot's descriptor loader.
3. The phrase's native result allocation and row selection.
4. A fresh Python `array('d')`, a native-to-Python result copy, and native result
   release. Inputs and intermediate snapshots are destroyed with the call.

The double input snapshot is deliberate reuse of two existing boundaries,
not an optimized design. Failure status never returns a native owner. After
success, Python releases the owner in `finally`, including an injected output
allocation failure. Repeated calls launch no compiler or subprocess.

## Correctness and recovery

Eight cases compare the Python-to-Mojo call, a separately compiled direct Mojo
executable, and an independent Python row-list oracle, byte-for-byte and by
shape. They cover mixed masks, all rows, empty selection `(0, 3)`, empty input,
zero-width rows, one row, one column, and duplicate rows. The main invoice case
also has a literal expected result independent of either implementation.

Ownership checks cover unchanged inputs, distinct repeated results, input and
output mutation isolation, snapshot isolation, reversed input storage, result
survival after callable/input destruction and collection, and native release on
output conversion failure. A separate Python-to-Mojo check preserves signed-zero
and quiet-NaN payload bits; the direct executable's numeric fixtures use integers.

Each rejected input is followed by a successful call on the same prepared object.
Cases include misaligned row counts, wrong ranks, shape/storage disagreement,
negative/overflowing dimensions, wrong dtype, and nonbinary/negative/NaN/infinite
masks. Two oversized shapes exercise a row count that would wrap to two and a
second dimension above the native integer limit. Python rejects both before
constructing the native descriptor. A malformed native descriptor call must return an invalid-argument status
with no owner. The direct executable also recovers after a length mismatch and
a nonbinary mask within one process. Details are in `results.json`.

## Measurement boundary

Compilation of the wheel, fixture shared library, and direct executable is
recorded separately as wall time. First fixture preparation measures shared
library loading and ctypes binding; subsequent preparation measures repeated
binding with the loader already warm (five blocks of 200 constructions). There
is **no runtime parsing or code generation** in this fixture factory. These
numbers do not estimate the cost of a future general `jj.prepare` implementation.

Repeated calls use 5, 128 and 2048 rows, three columns, and masks selecting about
two thirds of rows. Five blocks rotate/reverse method order. Each block uses
`min(200, max(5, 16000 // (rows * 3)))` calls per method. The methods are:

| Method | Timed work |
| --- | --- |
| `python_compiled` | Complete Python call, both snapshot layers, native filtering, Python output allocation/copy, release, and result destruction |
| `direct_native` | Same compiled phrase on pre-existing native nouns; native result allocation/destruction |
| `direct_with_input_copies` | Same direct phrase plus copies of both input nouns every iteration; native result allocation/destruction |

Every method changes the first sales value and consumes a rotating result atom.
Every timing checksum is checked against the independent oracle. Direct process
startup, fixture generation, imports, preparation, oracle work and contention
sampling are excluded from the call timers. Direct baselines do not include
Python conversion or output allocation/copy; the copied baseline is not a
complete end-to-end equivalent. Native timers include `keep` barriers; Python
includes normal dispatch, attribute lookup and checksum work. No component cost
is inferred by subtracting unlike measurements.

The largest shape has only five calls per sample. These are bounded exploratory
measurements with timing noise, not a general speed claim. Aggregate load and
process CPU snapshots before every sample are recorded without command lines
or host paths. A quiet machine, repeated processes and broader workloads were
not required or verified. See `samples.csv` for raw call timings and
`results.json` for build/preparation timings, hashes, environment, correctness
and contention evidence.

## Reproduce

From the repository root, with Pixi and uv on PATH:

```sh
python3 tests/trials/general-prepared/run.py
```

The driver copies the existing `pixi.toml` and `pixi.lock` into a disposable
directory here and uses `pixi run --frozen` with that manifest. Mojo remains
pinned to 1.1.0. Wheel building uses disposable copies of `python/` and `src/`;
`uv pip install --no-deps --target` installs the wheel into a separate directory.
The installed package and fixture use only the existing build tools and Python
standard library. No dependency is added. Both Mojo builds use
`--fp-mode contract=off` and this checkout's `src/` and `python/` include paths.
The driver removes its environment, copies, logs, install, wheel and binaries on
exit, including on failure. Only the evidence files remain.

For correctness without timing loops:

```sh
python3 tests/trials/general-prepared/run.py --check-only
```

This writes `verification.json` separately and leaves the recorded timing samples
alone. No core suites, demo, package-smoke, live systems, other checkouts, commits
or pushes are part of either command.

## Recorded outcome

On 2026-12-11 UTC, the replay passed eight three-way comparisons, seventeen
rejection and recovery cases, and twelve ownership checks. The wheel and native
drivers were built from `491b1f9` plus the six fixture sources identified by hash
in `results.json`. The host ran Mojo 1.1.0 and CPython 3.15.2 on macOS arm64
with ten logical CPUs.

First preparation took 80.83 ms. Warm preparation averaged 395.96 µs per construction
at the median of five blocks. The wheel took 40.36 s to build, the fixture shared
library 13.83 s, and the direct executable 13.80 s. Each table entry gives the
median per-call time over five samples.

| Rows × columns | Python compiled, µs | Direct native, µs | Direct with input copies, µs | Calls per sample |
| --- | ---: | ---: | ---: | ---: |
| 5 × 3 | 18.92 | 2.03 | 3.08 | 200 |
| 128 × 3 | 35.51 | 11.20 | 11.83 | 41 |
| 2048 × 3 | 316.15 | 133.60 | 136.80 | 5 |

The one-minute load average rose from 18.39 to 19.08 during the driver.
Aggregate process CPU readings before individual timing samples ranged from
497.4% to 875.7%. Timings include the copies described above and apply to this busy
host. The replay covered the full trial. Linux, concurrent calls, sustained
leak instrumentation, and broad core suites remain unverified for this fixture.

## Decision enabled

Existing compiled noun-level evaluation served this needed dyad through the
existing ownership boundary, even though the installed prepared grammar could
not express it. Confidence is high for the exercised value, shape and recovery
contract. Timings under contention do not establish stable performance; quiet-host
multi-process repetitions or a changed copy policy could change the comparison.
This experiment does not decide
general preparation syntax, dispatch, rank limits, borrowing, output buffers or
public ABI design. Those choices need another caller and evidence about which
part of the current boundary matters. This result supports that follow-up design
discussion; general prepared calls have not shipped.

## Selecting numerical disagreements

The [normal log-CDF study](../normal-log-cdf/README.md) supplies a second
caller. Which inputs make the high-precision and pinned SciPy references
disagree on zero or infinity? Keep the input and both answers together.
The existing compiled invoice dyad accepts this three-column table without
a change. The installed grammar still rejects both `different # records`
and `different copy records`.

```sh
pixi run --locked uv run --no-project --python 3.13 --with numpy==2.5.5 \
  --with scipy==1.18.0 --with mpmath==1.3.0 python -B tests/trials/general-prepared/disagreements.py
```

The [trial](disagreements.py) rebuilds the wheel and fixture library in
temporary storage. The real Boolean mask selects 662 of 28,623 rows.
The complement, all and none controls also matched NumPy by shape and
every bit. Mutating a result left both inputs and the next result intact.
Each layout permits a flat view sharing the table's storage.

[Two runs](disagreements.jsonl) at `11a991e` on an M4 under concurrent
load used 24 blocks of 32 calls per layout, rotating all six orders. The
three columns report median microseconds per call. Initial library binding
took 67.5 and 82.6 ms, separate from builds and repeated calls.

| Run | Table storage | Compiled dyad | NumPy indexing | Python input snapshots alone |
| --- | --- | ---: | ---: | ---: |
| 1 | Contiguous | 580.1 | 60.6 | 64.7 |
| 1 | Every other element | 1,155.2 | 71.8 | 568.3 |
| 2 | Contiguous | 745.0 | 74.8 | 88.0 |
| 2 | Every other element | 1,355.0 | 77.3 | 626.4 |

All routes start from the same Boolean predicate and table. The compiled
route converts the mask to Float64 (228,984 bytes), snapshots both inputs
(915,936 bytes) and copies them again into Mojo nouns. Every-other-element
storage also needs 686,952 bytes for the converter's temporary packed
table. The 15,888-byte native result is copied into a Python array whose
storage the returned ndarray views. These are logical payload sizes,
excluding metadata and allocator overhead. The independent snapshot timing
ends after preparing the two Python views, before calling Mojo. It cannot
be subtracted from the full timing to isolate the kernel.

Keep NumPy indexing for this caller. It won all 96 blocks, even beating
input preparation alone on all 48 strided blocks. This provides a reason
to examine the two copies before designing a general binding. It does
not settle the performance of a borrowed implementation or a larger
composition that keeps intermediates in Mojo.
