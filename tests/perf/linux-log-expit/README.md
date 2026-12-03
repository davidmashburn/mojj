# Native Linux log-expit postscan repeat

This is a research-only follow-up to commit `8dcabe231408eeed2a2c20476cc36c4f54a77e9f`
(the held-candidate timing repeat). Candidate **A: conditional postscan** replaces
the held fusion reader while baseline (`50433693590f5101e653906567758e1f9bbbac25`)
stays the shipped library. It changes no production module, public API, toolchain,
default task, or the preserved parent experiment in Git history. It cannot authorize
production promotion.

## Fixed inputs and isolation

Library base: `50433693590f5101e653906567758e1f9bbbac25`.
Experiment seed: `38a0100fbd84308bf25692e07f9e9dbb807f61bb`.
Parent experiment: `8dcabe231408eeed2a2c20476cc36c4f54a77e9f` (`experiment/linux-log-expit-dec03`).
Apply this harness delta on a branch named `experiment/linux-log-expit-postscan-dec03`.
Only that branch triggers `.github/workflows/linux-log-expit-postscan-dec03.yml`;
the December 3 held-candidate workflow remains on its original branch.

`candidate-source.mojo` is the frozen postscan A module from
the clock-free M4 follow-up
(SHA-256 `1faf62be4189ca4f4d9a3804b95ad67f91348968368e3e5967d188add7e91bcf`).
`held-source.mojo` is the prior held candidate retained only for the clock-free
map-count precheck (SHA-256 `56bf7231fb237017b4ef381046d0554a8252fd1f0399afa0ab44c249f16096c8`).
`candidate.patch` describes only its private `_mapped_numpy_sum` change using
relative paths and zero context (inspect/apply with `git apply --unidiff-zero`
in a disposable tree). The runner archives the base library twice into the output
directory and replaces that one file in the candidate tree. It checks identical
file sets and per-file hashes, retaining both hash manifests. It never patches
the checkout. The four-arm comparison uses one shared benchmark source and
identical build arguments within each FP mode, except library and output paths.

`provenance.json` records the source and harness hashes.

Before any timed work, the runner builds **instrumented** held and postscan libraries
only for `map-count-precheck.mojo` (not for `trial`/`replay`). It checks 64 cells
(32 timed cells × 2 FP modes) of dynamic `LogExpit.apply` budgets, including single-
and conflicting-NaN cases, against source-derived counts. Either conflict position may terminate the scan, depending on which NaN the target reduction selects. Non-instrumented baseline
and postscan trees must then pass the exact `replay.mojo` gate across both modes.
`m4-trial.mojo` preserves the original executable benchmark source. The new
`trial.mojo` retains its eager/compiled evaluation and runtime mutation sequence,
but exposes a single cell and arm per process. `replay.mojo` reuses the original
replay, adds ordered NaN cases at timed sizes, and prints exact eager/compiled
bits so baseline and candidate transcripts can also be compared. The M4 report
held timing conclusions because its idle gate failed; it supplies no elapsed
performance baseline for this repeat.

## Predeclared protocol

The runner requires native Linux x86-64. The workflow uses a standard
`ubuntu-24.04` GitHub-hosted VM, read-only repository permissions, pinned existing
checkout/setup/upload actions, locked Pixi environment, no cache writes, and no
OpenBLAS dependency. Compiler/CPU, affinity, source/binary hashes, image/run IDs,
build commands and options are recorded. Hosted virtualization is a limitation;
this is not a dedicated-machine or architecture-wide result.

Both default FP contraction and `--fp-mode contract=off` are built and tested.
Each mode builds baseline and candidate trial and replay executables (eight
builds total). Exact correctness is required within each mode; differing modes
are not pooled. All semantic checks finish before timed calibration begins.

There are 32 cells per mode: sum and mean at n=0 (finite empty only), and n=32,
8192,65536 with each of five cases: bounded finite [-8,8), one positive quiet NaN,
one negative signaling NaN, conflicting quiet/signaling payloads in order AB,
and the same payloads in order BA. The empty case tests reduction overhead and
empty-mean NaN semantics. n=32 retains the M4 small case; the replay also checks
n=1 and reduction-tree boundaries. Empty/small measurements are overhead checks,
not evidence for large-array throughput.

Four arms are baseline eager (A), baseline compiled (B), candidate eager (C),
and candidate compiled (D). Every cell has 12 complete adjacent four-arm blocks:
ABDC, BCAD, CDBA, DACB for seed 117, then the same orders for seeds 261 and 501.
Each arm occupies each position three times; every arm pair has six observations
in each relative order. All arms receive identical seeded input, mutation
sequence and repetitions within a block. Each observation runs in its own
process pinned to the same allowed logical CPU. Startup, input construction,
oracles and warmup are outside the executable's timed loop. No unrelated
processes are killed. Modes and cells are serial; comparisons across cells,
modes, or separate jobs are not timing evidence.

Before timing, each process checks the original input and all 17 lane-zero
mutation states against explicit public eager map followed by sum/mean. It
constructs the expected ordered rolling UInt64 sink outside the clock, warms up
17 calls of its selected arm, and checks the timed sink bit for bit afterward.
The raw first/last result bits, 17-state oracle hash, sink and expected sink
must agree across all four arms, including NaN sign/payload. These are integers,
never floating-point text or NaN-aware numeric equality. An ordered rolling hash
avoids the original XOR sink's cancellation for repeated NaNs with even reps;
the per-state exact comparisons independently check the actual results.

Two calibration rounds per cell use all four arms. Repetitions are adjusted
toward 5 ms using the slowest observed arm, clamped to [1,100000], and then frozen
for all 12 blocks. Calibration rows are retained and excluded from summaries.
There are 3072 formal sample rows, 512 calibration rows, and 256 untimed smoke
rows if the run completes. No missing blocks, duplicates, selective outlier
removal, retries, or adaptive stopping after seeing a promising ratio are allowed.

## Gates fixed before results

Each comparison reports the median ns/call for each arm, median of within-block
control/candidate ratios, median paired ns/call saved, all 12 raw ratios,
relative ratio IQR, and medians for both relative orders. Ratios above one favor
the candidate. The ratio is a paired statistic, not the ratio of two medians.

- Integrity: all replay processes and mutation-state checks pass; exact replay
  transcripts match baseline/candidate within each mode; every formal cell has
  all four arms in all 12 prescribed blocks with equal repetitions and sinks.
  A correctness failure aborts the trial before a performance decision.
  Each replay transcript must contain exactly 5538 checked result pairs.
- Credibility: all measured blocks are 0.25–250 ms, ratio IQR/median <=0.25,
  both relative orders are present, and selected-CPU steal time across the
  measurement interval is <=1%. Eager A/C and baseline eager/compiled A/B must
  each have median ratio in [1/1.05,1.05], at least 10/12 ratios in
  [1/1.10,1.10], and both order medians in that wider interval. A failed control
  makes that cell inconclusive. These checks cannot detect all VM interference.
- Useful finite gain: at n=8192 and 65536, for sum and mean in both modes,
  both B/D and C/D must be credible, have paired median >=1.10, at least 10/12
  ratios >=1.05, and both order medians >=1.05. All eight finite cells must pass
  for the aggregate finite-gain flag. Cell-level results remain available.
- Single-NaN and empty/small guard: B/D median >=1/1.05, at least 10/12 ratios
  >=1/1.10, and both order medians >=1/1.10, with credibility passing.
- Conflicting-NaN fallback: at both large sizes, both payload orders, sum/mean
  and both modes, B/D median >=1/1.10, at least 10/12 ratios >=1/1.15, and both
  order medians >=1/1.15. Report the measured penalty separately from finite
  gain; never average it away. Fallback failure with credible useful finite gain
  motivates bounded fallback work, rather than promoting the existing candidate.

No useful finite gain, failed controls, or noisy evidence means hold/inconclusive.
Useful finite gain with any guard failing merits further work with that failing
guard named. All gates passing merits an independent repeat and full integration
validation. `production_promotion` is always false. A single shared-VM result
does not establish optimization benefits for M4 or general x86-64 machines.

## Budget and reproduction

The workflow job has a 15-minute hard limit; its run step is capped at 12 minutes.
The driver has one 660-second total command budget, including all builds,
replays, calibration and observations. Each build is capped at 70 seconds,
each replay at 40 seconds, synthetic tests at 30 seconds, and other commands
at 12 seconds or the remaining budget. A timeout kills only that command's own
process group, retains partial evidence and writes `FAILED.json`. Incomplete
results have no `COMPLETE.json` and cannot support a timing claim.

Cheap harness validation, with no compiler or clocked benchmark:

```sh
python3 -m unittest discover -s tests/perf/linux-log-expit -p 'test_*.py'
```

Native job command after locked Pixi setup, from the repository root:

```sh
export PATH="$PWD/.pixi/envs/default/bin:$PATH"
export MODULAR_HOME="$PWD/.pixi/envs/default/share/max"
export MODULAR_TELEMETRY_ENABLED=0
python3 tests/perf/linux-log-expit/run.py --output build/linux-log-expit-dec03
```

Use a new output directory for each run. Artifacts retain raw CSV samples,
per-process stdout/stderr, replay transcripts, protocol, environment, calibration,
commands, hash manifests, host interval, summary, and completion/failure marker.
Recompute with `summarize(validate(list(csv.DictReader(...))), host_credible)`
from `run.py`; do not infer success from the hosted job's exit alone.
Local preparation runs only synthetic tests and clock-free smoke; it honors the
parent event/closed/deadline signals and skips compiler work while the cooperative
M4 timing lock is present. The parent owns hosted launch, cancellation monitoring,
artifact review and any later integration decision.
