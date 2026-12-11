# Retained OpenBLAS: packaged serial matmul experiment

This trial addresses the locally testable part of S2 and the detailed December 2
handle-lifetime/provider rows in `origin/project-planning:plans/work-packages.md`.
It compares public `jj.matmul_native` with the actual public
`jj.load_openblas_matmul` factory and its retained `provider.matmul` method.
Both import a freshly precompiled **`mojj.mojoc`**, with no source import root.
It does not change library dispatch, dependencies, thresholds, or thread policy.

The earlier native Linux handle-lifetime numbers came from a scratch bridge;
packaged native Linux provider correctness was already verified. Neither is
repeated as a Linux performance result here. This experiment uses the packaged
implementation directly. Its retained callable borrows the caller's live
`OwnedDLHandle`; the owner and provider remain alive for every call in one shape's
process. Construction and calls are serial, including configuration queries.

## Reproduce (experiment version 1)

From the repository root, with the existing pinned Pixi environment and a trusted
OpenBLAS **0.3.x LP64** library selected by the caller:

```sh
# Supply the library on this host; no default search, download, or dependency.
OPENBLAS_LIBRARY=/path/to/trusted/libopenblas.so
python3 tests/perf/dense/retained-openblas/run.py \
  --library "$OPENBLAS_LIBRARY" \
  --output tests/perf/dense/retained-openblas/replay-results
```

Use the appropriate `.dylib` on macOS. The same command accepts an unsuffixed
LP64 OpenBLAS `.so` on native Linux. Linux execution/timing is unverified here.
Python uses only its standard library. Existing ABI/lifetime fixtures require
the system C compiler; **those test doubles are never used for timing**.
An output directory must be empty and must remain inside this trial. Twelve
paired blocks are the default; `--pairs` accepts even values from 2 to 24.

`run.py` records schema/experiment version, Git and planning revisions, pinned
Mojo/Pixi/Python versions, exact commands with portable path placeholders,
all library source hashes, fixture/harness/toolchain-input hashes, package and
executable hashes, and the caller-selected provider's basename, SHA-256,
configuration, reported thread count, and parallel mode. No personal or absolute
installation path is retained. `$ROOT` denotes the repository, `$BUILD` a
temporary directory inside this trial, and `$OPENBLAS_LIBRARY` the selected file.
Temporary packages, executables, and compiled fixtures are removed after use.

## Measurement and correctness policy

The original 32³, 40³, 128³, and 128×32×64 shapes are retained; 8³ and 64³ add
context. Fixtures reuse `matrix` from `tests/test_openblas.mojo` and the same
dyadic formula used in `dense/dispatch-matmul`. Every call cycles through seven
bounded, changing input pairs. Inputs are integer numerators over 16; independent
integer dot products divided by 256 give exact whole-output oracles at these
sizes, including with FMA or a different reduction order.

Each shape runs in a fresh process, with one real handle and one provider. Seven
calls per backend warm up the timed loop. Seven-call calibration probes choose
a **common** repetition count targeting 5 ms for the faster method, bounded to
7–19,999 calls in multiples of seven. Twelve pairs alternate native/provider
and provider/native. Within each pair the repetition count and variant offset
are identical. There is no outlier deletion or adaptive stopping.

Call timers include the allocating Noun APIs, validation, output initialization,
the multiply, loop/indexing overhead, an observable first-element checksum,
`benchmark.keep`, and scoped result cleanup. They exclude fixture generation,
correctness checks, process startup, handle opening, ABI negotiation, and symbol
resolution. Handle opening and factory construction have separate raw timers.
The first provider multiply, before matmul warmup or correctness calls, is also
recorded separately. These initialization observations are single samples per
fresh shape process, **not cold filesystem/cache or process-startup estimates**;
their sum is not the steady-state call cost. No reopened-per-call comparator is
substituted for the actual retained implementation.

Each process receives one-thread environment requests for OpenBLAS, Goto,
OpenMP, and vecLib. `openblas_get_num_threads()` must report one before and after
timing; `openblas_get_parallel()` records the provider's build mode. No thread
setter is called and the parent environment is unchanged. These checks do not
prove CPU isolation or independently trace worker threads. No Accelerate path is
called by either measured method.

Before timing, every element of all seven inputs' results from both backends is
checked against the integer oracle. Python independently reconstructs and checks
every timed batch's first-element checksum exactly. After timing, every input
element is checked for mutation, provider outputs are rechecked, and an earlier
output is checked after another output and both inputs are mutated. The existing
packaged OpenBLAS suite additionally checks results surviving owner/input/provider
destruction, serial reuse through multiple objects/owners, malformed inputs,
LP64 limits, and all empty axes.

The existing fixture script runs against this same package, retaining load/unload
counts, zero DGEMM calls for empty/rejected products, configuration-query counts,
ABI rejection without a DGEMM probe, and compile-time rejection of escaped or
moved library owners. The real library is also run through that correctness
executable. Test doubles establish contract/lifetime behavior; they supply no
performance evidence. A missing library raises, and the retained provider has
**no native fallback**. Failure to load, negotiate, resolve, verify, or report one
thread aborts the experiment and records a specific blocker. Timed shapes are
all nonempty, so successful retained calls enter its resolved DGEMM path.

Extra real-provider controls record raw Float64 bits/classifications for positive
and negative infinity, NaN, negative zero, a subnormal, finite overflow, and
infinity times zero. Signed-zero and NaN payload equality are not promised by
this API. A 17×19×13 non-dyadic product checks both paths within
`5e-15 * sum(abs(products))` per element; these few fixtures do not establish
general numerical equivalence or conditioning guarantees.

## Evidence and scope

The captured result and its limitations are in [RESULTS.md](RESULTS.md).
Raw invocation output includes setup, calibration, correctness markers and all
timed batches. CSV durations retain integer nanoseconds and repetition counts;
paired ratios are computed from matching blocks, not ratios of medians.

This remains an experimental host-specific comparison. Concurrent compilation
on the macOS arm64 host limits inference, especially for small differences.
No automatic dispatch decision follows. S2 still needs actual packaged timings
on native Linux, other hosts/regimes, and a defined and tested concurrent-use
contract before considering automatic dispatch. There is no CI dispatch,
remote access, broad build, or core-library edit in this trial.
