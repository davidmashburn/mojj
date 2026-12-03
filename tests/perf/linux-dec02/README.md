# Disposable native Linux experiment

The branch workflow now runs only the [handle-lifetime follow-up](#handle-lifetime-follow-up).
The original `run.py` and all three original trial sources/protocols below are
unchanged and remain directly runnable on Linux.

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

## Handle-lifetime follow-up

Run `python3 tests/perf/linux-dec02/handles.py --output build/linux-perf-dec02`
on native x86-64 Linux. It builds a fresh package from exactly `5043369` and one
small binary using the locked Mojo 1.1.0 toolchain. This dedicated stage omits
predicate and broadcast work; the original driver remains available separately.
The same experiment branch, standard `ubuntu-24.04` public runner, pinned
Actions/Pixi versions, no caches/secrets, unprivileged apt download/extraction,
15-minute job and 12-minute step limits remain. The follow-up imposes a
10-minute internal deadline and kills a timed-out command's entire process
group. Two serial builds have 180-second bounds; trial children have 40-second
bounds. Nothing is installed system-wide or changed in production code.

Predeclared arms, for the same four shapes listed above:

* `native`: the allocating public `matmul_native` API.
* `scoped`: the **unmodified** `dense.openblas_product`, including per-call
  load, symbol resolution, call and handle destruction.
* `retained`: identical LP64 validation, zeroed allocation, CBLAS arguments and
  result construction, using a callable resolved once per child process with
  its owner alive. Load/resolve/destruction are outside its timed loop.

Each observation gets its own exec'd process. A retained handle must never
coexist with the scoped arm: it would prevent unloading and contaminate that
control. The driver probes the extracted provider in its own process; children
close their thread-query handle before preflight/timing. Every child verifies
all seven full product matrices, dtype/shape, malformed inputs and empty cases
before timing. The timed loop preserves the original seven dyadic input
variants, `v=(rep+block%7)%7`, `pos=(rep*23)%output_count`, accumulating
actual/expected scalar sinks and `keep(sink)`. It checks the sink after the
clock. Full matrices are checked in preflight, not on every timed call.
Python independently reconstructs the integer products and rejects even
matching actual/expected sinks if they differ from that oracle. Warmups and
oracles are outside the timer and are not performance samples.

Each arm calibrates separately, starting at seven calls and targeting 20 ms,
in multiples of seven, at most 140,000 calls and four attempts. A calibrated
block must fit 250 ms (or abort if even seven calls do not fit). At the cap,
a block is allowed to miss the target if it still exceeds the original
100-microsecond floor. This bounds the slow scoped side while giving the fast
side enough work. Repetitions differ; all arms share the same changing input
and sink **prefix**, and each sink is checked against its own repetition
count. Compare ns/call, never raw elapsed time or unequal-length sink sums.
Twelve blocks use all six arm permutations twice. Every pair runs in each
relative order six times; each arm occupies each position four times.
Shape order rotates across blocks.

The original effect-size, order, duration and spread gates apply independently
to native/scoped, native/retained, and scoped/retained. For this follow-up,
require median control/candidate ns/call ratio >=1.10, eleven of twelve
>=1.05 (still allowing only one dissenting pair), both order medians >=1.05, every
block >=100 microseconds, relative IQR <=25%; regressions use reciprocals.
Otherwise the result is inconclusive. Missing, duplicate, corrupt, out-of-order
or invalid-sink observations abort completion. `COMPLETE.json` requires four
shapes, twelve blocks, three arms: **144 observations and 12 pairwise summaries**.
All calibration/check rows, repetitions, exact raw child CSVs, normalized
`samples.csv`, commands, stderr and whole-process GNU-time resource logs are
retained. Partial runs retain raw output and `INCOMPLETE.json`; no provider path
produces `SKIPPED.json`, never a complete comparison. The artifact upload pattern
is unchanged and excludes binaries. Require `COMPLETE.json` before interpretation.

Provider eligibility requires the actual extracted LP64 **OpenBLAS 0.3.26**
identity and a queried thread count of one; a newer version, ILP64, fixture or
wrong thread count fails closed. `environment.json` records the resolved path,
file hash, returned configuration/thread count, requested thread environment,
CPU/VM/runner identity, source/workflow/toolchain/package hashes, and protocol.
`openblas-package.txt` retains the Ubuntu package version/architecture/hash;
`ldd` output records linked dependencies. Children query the actual thread
count themselves. Requested threads alone do not establish actual threads.

This separates handle-lifetime overhead from an allocating retained-provider
call. It does **not** time a pure GEMM kernel, establish an exact additive loader
cost, change Linux provider support, or justify a public dispatch threshold.
Process startup, repeated preflight, cache/turbo/VM load, and different loop
lengths remain sources of uncertainty. The gates are exploratory, not confidence
intervals or a family-wide claim. RSS is whole-process, not allocation counting.
There is no load/resolve-only timing arm. No M4 performance conclusion is drawn.
For cheap local ABI/correctness checks only, compile `handles.mojo` and pass
`M K N fixture-library native|scoped|retained 14 6 check`; this path performs
full checks plus the identical checked sink loop without reading a clock.
The Linux driver rejects macOS, and the binary rejects macOS `time` mode.
