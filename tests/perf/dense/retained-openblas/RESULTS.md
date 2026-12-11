# Packaged retained-provider capture: December 11, 2026

The locally testable S2 retained-provider comparison ran successfully on Apple
M4, macOS arm64 (Darwin 27.2.0), with concurrent compilation. The real packaged
provider passed correctness/ownership gates and supplied all retained timings.
This is **experimental macOS evidence**, not a native Linux timing result or a
dispatch/crossover recommendation. The planning branch itself is unchanged.

Capture: 2026-12-11 05:12:27–05:12:59 UTC. Toolchain: Mojo 1.1.0 (`8189361e`),
Pixi 0.81.0, Python 3.14.7. Implementation base:
`491b1f969036adae9767f781b96f4b46ed05f74b`; planning reference:
`9d6b4c2195e03658f46d4a76bfb031f87573c15d`. The new trial files were uncommitted;
their exact hashes and all imported source/fixture hashes are in
[environment.json](results/environment.json).

The executed driver command was:

```sh
python3 tests/perf/dense/retained-openblas/run.py \
  --library "$OPENBLAS_LIBRARY" \
  --output tests/perf/dense/retained-openblas/first-run
```

`$OPENBLAS_LIBRARY` was the caller-supplied real LP64 library below. The completed
`first-run` directory was renamed to `results` for retention; no measurement was
discarded. [README.md](README.md) specifies the version-1 replay command/policy;
the manifest records every actual build and executable invocation, using portable
path placeholders. Default `--pairs=12` and the six fixed shapes were used.

## Provider and artifact identity

| Item | Recorded value |
| --- | --- |
| Selected library basename | `libopenblasp-r0.3.34.dylib` |
| Configuration | `OpenBLAS 0.3.34 DYNAMIC_ARCH NO_AFFINITY USE_OPENMP vortexm4 MAX_THREADS=56` |
| Reported threads | `1`, checked before and after every shape's timing |
| Parallel mode | `2` (OpenMP build) |
| Library SHA-256 | `aeb5f40d3b5cc0fca84e05e90b8e7da6921cea2c33ca701062b0ccd7b4caf117` |
| `mojj.mojoc` SHA-256 | `f8f5dc58e3915ff7242a1714aca5bb797aca8758b051685f87dcd12c2270e013` |
| Trial executable SHA-256 | `7a58f3911a164dbef7ad1994d0442f417d0a79d2164b21ddc94fd14f6ba809b9` |

Provider-file and source hashes were checked again after measurement. The driver
supplied one-thread requests only in child environments. It called no thread
setter. Two `mojo` processes were observed both just before and just after
measurement; there were three before this trial's build. These are process-count
snapshots, not utilization measurements or continuous telemetry.

## Whole-call samples

All 144 timed batches (72 matched pairs) passed their independently reconstructed
changing-input checksum. Every ratio below is **native / retained OpenBLAS** for
a matching pair; a value above one means retained was faster. Times are medians
in microseconds. Raw nanoseconds, repetition counts, pair order, checksums, and
all ratios in time order are retained without filtering.

| M×K×N | Native µs | Retained µs | Paired median ratio | Paired min–max | Calls per batch |
| --- | ---: | ---: | ---: | ---: | ---: |
| 8×8×8 | 0.401 | 0.476 | 0.865 | 0.763–0.924 | 11,662 |
| 32×32×32 | 11.901 | 3.852 | 3.092 | 2.378–4.145 | 1,519 |
| 40×40×40 | 27.482 | 6.859 | 3.938 | 3.122–4.725 | 875 |
| 64×64×64 | 87.594 | 39.320 | 2.232 | 2.071–2.385 | 133 |
| 128×128×128 | 823.357 | 251.929 | 3.320 | 2.330–3.956 | 21 |
| 128×32×64 | 85.286 | 61.768 | 1.399 | 1.319–1.545 | 84 |

[Raw samples](results/samples.csv) · [Paired summary](results/summary.json) ·
[Complete raw invocation output](results/runtime.log)

All twelve pairs favored native at 8³ and retained at each other shape in this
capture. Host contention and within-shape variation prevent interpreting these
as portable speedups. No statistical independence across blocks is assumed and
no inferential confidence interval or practical crossover is claimed.

## Initialization is a different cost

Each row is one fresh process's actual provider initialization, excluded from
steady-state batches. The first multiply uses that row's shape and keeps its
result alive, so it does not include output destruction. It is observed before
any matmul warmup or oracle execution. Opening may include OpenBLAS/OpenMP loader
initializers, whereas the factory checks configuration and resolves DGEMM.
Process startup, unloading, and filesystem-cold behavior were not measured.

| Shape | Handle open µs | Provider factory µs | First unwarmed multiply µs |
| --- | ---: | ---: | ---: |
| 8×8×8 | 10,017 | 52 | 34 |
| 32×32×32 | 8,783 | 28 | 28 |
| 40×40×40 | 10,220 | 28 | 41 |
| 64×64×64 | 9,322 | 36 | 106 |
| 128×128×128 | 7,948 | 34 | 227 |
| 128×32×64 | 8,027 | 64 | 102 |

[Initialization and calibration raw data](results/initialization.csv).
These six single observations establish the timer boundary; they do not estimate
reopening on every call or a cold-start distribution. This trial makes no new
retain-versus-reopen speed claim. The historical Linux scratch-bridge experiment
and its loader policy remain separate evidence.

## Contract verification

| Requirement | Observed evidence |
| --- | --- |
| Actual packaged provider, not Accelerate or silent fallback | Successful real-library factory/identity query; nonempty shapes enter retained DGEMM. Native uses public `matmul_native`. The retained implementation has no fallback. All executable builds import `mojj.mojoc`, not `src`. |
| Correctness on changing inputs | Both paths pass all elements of all seven variants for each shape against exact integer oracles; all 144 timed first-element checksums match exactly. Post-timing provider oracles also pass. |
| Input/result ownership | All measured inputs unchanged after timing; earlier result survives mutation of another result and both inputs. Existing packaged suite passes result survival after inputs/provider/owner destruction and serial reuse through separate objects and owners. |
| Handle/callable lifetime | Existing fixture trace: nine loads, nine unloads; the one-call owner unloads with `config=1 gemm=1`; retained serial reuse unloads with `config=3 gemm=50`. Both invalid-owner programs fail compilation as expected. |
| Empty/invalid/absent provider | All empty-axis and malformed/storage/LP64-bound checks pass. Fixture DGEMM count stays unchanged for empty/rejected products. Seven rejected ABI/symbol configurations make zero DGEMM calls. Missing library raises; there is no retained-provider fallback. |
| Non-dyadic finite values | Both paths meet `5e-15 * sum(abs(products))` per element at 17×19×13; retained maximum absolute error is `6.661338147750939e-16`. |
| Exceptional values | Both paths return positive/negative infinity for `±inf * 1`, NaN for `nan * 1` and `inf * 0`, positive zero for `-0 * 1`, the exact `1e-310` subnormal for `1e-310 * 1`, and positive infinity for `1e308 * 2`. Raw bits are retained per process. These observations are not a general payload/sign or arithmetic-order guarantee. |

[Per-shape correctness](results/correctness.json) ·
[Packaged real-provider and fixture suite log](results/contracts.log) ·
[Fixture lifecycle trace](results/fixture-trace.log) ·
[Escape rejection](results/fixture-escape.log) ·
[Move rejection](results/fixture-move.log) · [Build log](results/build.log)

Compilation succeeded with seven pre-existing `strings.mojo` unreachable-code
warnings during package precompilation. There were no runtime errors.

## Closure and remaining scope

**High confidence** that this saved run measures the actual caller-retained
packaged provider, with the stated correctness and ownership checks: raw logs,
source/package/provider hashes and negative controls agree. Discovery of a
package/source identity mismatch, failed checksum, or an unrecorded provider
fallback would change that conclusion.

A final independent data reconciliation matched all 144 raw invocation rows to
CSV records, all 72 pair identities to the six expected shapes, all per-shape
summaries to their raw samples, all 91 saved source hashes to current files, and
the lifecycle/compile-failure controls to their logs. The 15 retained files have
working local report links and contain no personal installation paths. No
temporary build directory remains. Actual DGEMM entry was inferred from the
hashed implementation's unconditional nonempty call; external call tracing was
not performed.

The locally testable part of S2 is closed by this trial: actual-package matmul
comparison over the original shapes, explicit setup/call boundaries, caller
library selection, one-thread controls, correctness/ownership/exception/empty
contracts, and replayable raw evidence. Full S2 remains open. No planning-row
status is changed outside this directory.

Confidence in generalizing these ratios is **low**. The run is short, single-host,
serial, and contended. Elapsed batch timers are quantized in 1,000 ns increments;
per-call values come from batching. The seven small input pairs reuse cache and
allocation behavior. Only contiguous rank-two Float64 matmul is measured; solve,
concurrent provider calls, large/streaming workloads, thermal/affinity controls,
other providers/hosts and native Linux performance remain unverified. A quiet
native Linux replay of this actual packaged harness and other caller workloads
would change the portability assessment; automatic dispatch needs its own
evidence and concurrent-use contract.

Full `pixi run test`, `demo`, `package-smoke`, UI checks, hosted CI, and remote
execution were skipped as outside this bounded trial. No dependency, threshold,
global thread setting, commit, push, or external write was introduced. All
temporary compiled artifacts were removed; source and raw evidence remain here.


The capture driver and its original source hashes are preserved at `0fe3a40`.
The reviewed replay checks both backends for a zero of either sign and the
exact subnormal product. All 42 saved exceptional-value rows passed those
checks. The replay now reports its host and compiler-process counts separately
from any interpretation of contention. Timing samples are from the original run.
