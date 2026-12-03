# Disposable native Linux experiment

The benchmark uses Mojj at `50433693590f5101e653906567758e1f9bbbac25`.

The intended environment is **one standard GitHub-hosted `ubuntu-24.04`
x86-64 VM**, not dedicated bare metal. There is one serial job with a hard
15-minute limit, a 12-minute experiment step, and an internal 11-minute budget.
Installation and compilation may exhaust that budget; no duration or speedup
is promised. No larger runner, privilege, apt install, schedule, PR execution,
secret, repository write permission, or external result service is needed.
The sole result upload is the pinned Actions artifact, retained for seven days.
Pixi caches and activation hooks are disabled; the installed locked environment
is used directly. The three action pins and Pixi version match `linux.yml`.

## Predeclared comparison

All trials use Mojo 1.1.0, `--fp-mode contract=off`, seed 47, eight retained
blocks per cell, and both arms adjacent on the same runner. Order alternates
AB/BA (four each). Setup, full correctness checks and calibration are outside
the retained timing. Changing inputs and checked sinks prevent constant-product
reuse. This is a warm, allocating API experiment; it excludes Python conversion.

* **Predicate-axis:** public separately evaluated words versus composed `of`,
  using the checked-in `phrases.mojo` and timing loop. Exact M4 public geometries
  `1x7x1`, `33x1021x1` (contiguous), `1x262147x3`, `1x4095x1024` (strided),
  reducing axis `_2`. All nine original cases remain: full scans, first/last/mixed
  NaN decisions, integer sign, and integer/Bool constant classifications.
  Output dtype, shape and all values match the separate-word oracle before
  timing. Each block checks the rotating sink. Each arm calibrates separately
  as in the M4 trial; compare ns/repetition, never raw elapsed times. Strided
  data-dependent public compositions intentionally exercise the current fallback.
* **Broadcast:** identical scratch copies of the existing trial compile against
  `9d4f9eaf52830304157ebb3dedccef3d9259914e/src` and current `src`. Cases
  `outer`, `alternating`, `padded`, `same`, both `add` and `log` (xlogy), retain
  exact M4 shapes and value construction from `broadcast/compare.py`. Each pair
  has identical repetitions, input seed (`47 + block`) and exact checked sinks.
  The added full coordinate oracle uses addition and the scalar xlogy oracle
  already used by `tests/scipy/entropy/replay.mojo`. Historical source comes
  from local Git objects, not a second network fetch or an untrusted PR.
  This reproduces the recorded historical-library control; intervening library
  changes mean it does not isolate the causal effect of a single coalescing patch.
* **Dense Float64:** build a fresh `.mojoc`, then compile the allocating public
  `matmul_native` trial against it. Shapes `32x32x32`, `40x40x40`, `128x128x128`,
  `128x32x64` match the M4 packaged trial. Reuse its seven changing dyadic input
  variants, triple-loop full-product oracle and exact metadata/value checks;
  check public `matmul` too. Both timed arms use identical repetitions and a
  checked rotating scalar sink. `n` in the normalized CSV means input atoms
  for predicate-axis, output atoms for broadcast, and M*K*N work for matmul;
  full shapes are always retained.

Linux public matmul has **no OpenBLAS dispatch** at this revision: the optional
provider is guarded by `CompilationTarget.is_macos()`. The scratch OpenBLAS arm
explicitly loads LP64 OpenBLAS, uses Int32 CBLAS
arguments, copies the existing public validation/allocation/result construction,
and includes scoped library/symbol loading in each timed call. It is not a
public Mojj backend change. The driver records the actual library path, SHA256,
OpenBLAS configuration and queried thread count. Requested and queried threads
must both be one; ILP64, missing query symbols, or no eligible library means a
recorded skip. The runner checks system libraries first and can also use the
Ubuntu `libopenblas0-pthread:amd64` package extracted under the job’s temporary
directory. The setup log records its package version. Native-only raw
blocks are retained, labeled unpaired, and cannot establish a BLAS speedup.

`openblas_stub.c` is a **correctness-only ABI fixture**, never an eligible
performance provider. No stub is built or used by the proposed Linux job.

Per cell, use the median of paired control/candidate ns-per-call ratios. A
practical win requires median >=1.10x, at least seven of eight ratios >=1.05x,
both order-specific medians >=1.05x, all retained blocks >=100 microseconds,
and relative ratio IQR <=25%. A practical regression uses the reciprocal
thresholds. Everything else is inconclusive, including missing/invalid pairs,
failed sinks, provider absence, a build/run timeout, or incomplete output.
Malformed/missing data aborts finalization rather than being silently omitted.
`COMPLETE.json` is required before interpreting `summary.json` as a full run.
These are exploratory per-cell criteria, not a confidence interval, family-wide
claim, new dispatch threshold, or evidence about dedicated bare metal.

## Output and interpretation

The artifact retains `samples.csv` (each block, position, arm, repetitions,
elapsed ns and actual/expected sink), `summary.json` (ordered ratios, order
medians, spread and verdict), `commands.json`, raw stdout/stderr, build logs,
and `COMPLETE.json`. Expect 48 cells, 768 observations and 384 pairs if OpenBLAS
is eligible; otherwise 736 observations, 352 pairs and 32 unpaired native blocks.
No binary/package or baseline source archive is uploaded.

`environment.json` records CPU architecture, raw lscpu CPU model/hypervisor
fields, hosted/VM classification, toolchain, Git/base revisions, source/package
hashes, runner image and thread environment. Other files preserve virtualization,
CPU affinity, load, ldd output, and `/usr/bin/time -v` peak whole-process RSS and
page faults. RSS includes startup and all arms; it is not per-operation memory.
Allocations are not measured: the existing interposer is Darwin-specific.

`m4-reference.json` extracts 48 equivalent cells from the checked-in M4 data,
with source hashes: axis strict/seed 47 (six pairs), broadcast (five pairs,
different historical seeds), dense Accelerate (12 pairs). Read the original
[predicate-axis](../fusion-research/predicate-axis/README.md),
[broadcast](../broadcast/README.md), and
[packaged matmul](../dense/dispatch-matmul/RESULTS.md) reports. Compare direction
and within-host ratios for matching workloads, not absolute times across CPUs.
The scratch dense sink and OpenBLAS library differ from the M4 trial's pointer
sink and Accelerate; no equivalent Linux crossover threshold is implied.

## Running the comparison

A push to `experiment/linux-perf-dec02` starts the job. The runner checks
that library source, manifest and lockfile match the benchmark revision.
Run the parser tests locally with
`python3 -m unittest discover -s tests/perf/linux-dec02 -p 'test_*.py'`.

Before interpreting results, check the artifact for `COMPLETE.json`, passing
sinks and the chosen backend. A missing OpenBLAS leaves the dense comparison
unpaired.
