# Prompt latency

This measures the existing [11-line session](../phrase-extensibility/examples.mojj)
through the actual prompt implementation. Its five definitions bind four names
and redefine `journey`; its six applications produce `9`, `9`, the steps
`3 -2 4`, `9`, `9`, and `5`. The earlier study reported 46.83 seconds for one
first run. That observation did not isolate cache state or provide repeated
samples, so it is context rather than a paired baseline. A separate
[function reuse measurement](#function-reuse-in-one-session) compares two
ways to submit the same phrase after changing its input.

A [recipe lookup comparison](recipe-lookup.md) measures three unrelated
submissions and one matching phrase with and without the first-word filter.

## Recorded observations

Captured on 2026-12-04 with an Apple M4, 10 logical CPUs, macOS 27.2.1, and
Mojo 1.1.0 (`8189361e`). Each column is **one process**, not a population
estimate. Times are seconds for the original eleven lines.

| Component | Isolated empty cache | Same cache, next process | Default cache path |
| --- | ---: | ---: | ---: |
| Pixi/Python launch and import | 0.11 | 0.24 | 0.30 |
| REPL startup and imports | 8.57 | 10.63 | 10.39 |
| Five definitions | 63.27 | 10.43 | 41.61 |
| Four first expanded applications | 41.87 | 5.12 | 22.83 |
| Two already-seen expanded applications | 20.81 | 3.04 | 12.66 |
| **Launch to final result** | **134.64** | **29.47** | **87.82** |

The separate, uninstrumented original invocation took **22.49 seconds through
process exit** after the default cache had been populated. All six outputs
matched. This is one observation using the exact documented CLI command.

The default cache was not demonstrated warm: the reported directory contained
zero files at the beginning and 130 files (51.8 MB) afterward. The isolated
cache grew from zero to 92 files (22.4 MB); its second process retained those
same counts. Other agents can use the default cache concurrently.

In the appended same-process replay, the median application took 9.11 seconds
in the isolated empty-cache session, 1.02 seconds in the subsequent process,
and 6.69 seconds in the default-cache session. Repeating an expanded sentence
does not make a prompt submission equivalent to calling a precompiled numerical
kernel. All six application values in each original pass and replay matched
the expected transcript.

Host load averages ranged from 7.4 to 19.5 during the isolated pair; the default
cache session began at 15.9 and ended at 9.6. There were other compiler and
Python workloads as well as ordinary applications. The cache conditions and
time ordering are recorded, but these observations do not isolate cache effects
from contention. Confidence is high in the captured outcomes and timing
boundaries, and low in using one run to predict quiet-host latency. Repeated
measurements on a quiet host with the same cache conditions could change the
numerical conclusions.

The original schedule requested three pairs. It was stopped after one complete
pair to bound cost; the interrupted following sample is excluded and recorded
in the manifest. [Isolated-pair evidence](results/) and
[default-cache evidence](results-existing/) retain the ordered data.

## Reproduce

From the repository root, on macOS with the pinned Pixi environment:

```sh
pixi run --locked python3 tests/perf/prompt-latency/run.py \
  tests/perf/prompt-latency/results-rerun
python3 tests/perf/prompt-latency/run.py \
  tests/perf/prompt-latency/results-rerun --summarize
pixi run --locked python3 tests/perf/prompt-latency/run.py \
  tests/perf/prompt-latency/results-existing-rerun --existing-cache
```

The default run makes one pair of fresh prompt processes. Each pair gets an
isolated, initially empty `MODULAR_CACHE_DIR`; the second process reuses that
directory. The driver verifies the toolchain's reported cache location before
running. Shared caches are never cleared. Operating-system file caches and
CPU caches are left alone: **empty compiler cache does not mean a cold host**.
The cold-then-warm ordering is fixed because the first process populates the
cache for the second. Cache file counts and byte totals are retained; temporary
cache contents are removed after each pair.

`--existing-cache` uses the current environment's cache without clearing it and
runs one fresh prompt process instead of a pair. `--pairs N` increases the
number of pairs, or the number of processes with `--existing-cache`. Empty-cache
runs are expensive: start with the default rather than scheduling many pairs.
Workers have a 300-second limit; the latest completed line and pending line are
checkpointed so an incomplete run can be reported without treating it as a
completed sample.

Each instrumented process runs the original session unchanged, then repeats
all eleven lines once in the same REPL. The replay includes all five
definitions before their corresponding applications. Finally, the driver
times one uninstrumented `pixi run --locked mojj` invocation using exactly the
original session and the final pair's populated cache. All twelve results per
instrumented run and all six plain-CLI results must match the expected output.

## What is timed

`run.py` imports `bin/mojj` and wraps its existing `exchange` and `submit`
functions. It does not alter the application or generated Mojo cells. The
outer timer includes the Pixi launcher and Python startup. Monotonic
timestamps partition the prompt experience into:

- Launcher/import time, ending immediately before the original `run` function.
- Startup: spawning the Mojo REPL and completing the imports and `Session()`
  initialization cell, including its completion fence.
- Definitions: complete `submit` calls for the five `=:` lines.
- First applications: the first occurrence of an expanded application sentence.
- Reuse: subsequent occurrences of that exact expanded sentence, including two
  occurrences in the original pass and the six applications in the replay.
- Teardown after the appended replay, measured separately.

The expansion and pass number are retained for every line. `area` and the
explicit expanded area sentence are identical after expansion; the analogous
pair for total variation is identical too. There are four distinct expanded
applications in the original pass. A repeated expansion is an input-level
classification, not evidence of a compiler cache hit. Each submission still
creates a Mojo REPL cell and completion fence.

Application timing includes prompt work, compiler work, execution, and display
of these tiny inputs. It does not isolate compilation from evaluation, and it
does not estimate a precompiled phrase's numerical-kernel latency. Definition
timing includes compile-time syntax validation; a later application can still
pay additional specialization and code-generation costs.

The original-session result is time from launching the outer process to
completion of its eleventh line. `full_process_s` also includes the appended
replay and shutdown. The separate plain-CLI result measures the entire original
invocation through process exit.

## Evidence and limits

The result directories retain per-line timestamps, verified stdout, stderr,
ordered process summaries, source hashes before and after, toolchain/CPU/OS
details, compiler-cache sizes, and aggregate load averages around each run.
Unrelated process names and machine-specific home paths are omitted. The
machine is shared with other agents and applications;
these observations are not quiet-host measurements.

The original 11-line benchmark checks the transcript on every run. It does
not isolate the effect of any one optimization.

## Function reuse in one session

On 2026-12-26, [reusing a compiled function](../../../docs/CLI.md#how-execution-works)
cut median repeat time from **6.473 to 2.679 seconds** (2.42×) in six pairs.
Both paths printed the expected sum of squares each time. The first call on
`data is 2.0 _3.0` took 7.680 seconds uncached and 8.432 seconds with
preparation, in that order. Both printed `13.0`.

| New `data` | Result | Uncached (s) | Reused (s) | Print only (s) |
| --- | ---: | ---: | ---: | ---: |
| 1.0 2.0 | 5.0 | 5.6823 | 2.8460 | 3.0226 |
| 2.0 3.0 | 13.0 | 8.3275 | 4.0032 | 3.9707 |
| 3.0 4.0 | 25.0 | 5.6382 | 3.1555 | 2.1820 |
| 4.0 5.0 | 41.0 | 7.5007 | 2.5114 | 1.8066 |
| 5.0 6.0 | 61.0 | 7.2633 | 1.8849 | 2.4211 |
| 6.0 7.0 | 85.0 | 5.2295 | 1.7913 | 3.1040 |

This separate probe shared one Mojo 1.1.0 REPL, one `Session`, and the
`f74ef4a` library and Python helpers. Define `energy is sum of (times reflex)`
once. Time `submit` for `energy data` with the `40c13da` launcher (sends
`evaluate` each time) and the `f74ef4a` launcher (saves one function for
`(sum of (times reflex)) data`). For the control, time `exchange` with
`print("result> raw")`. All three timings include output and the completion
fence. Exclude noun assignments.

After the first calls, warm up each column once. Rebind `data` before each
row and rotate the three timing columns left one position per row, starting
in table order. The control median was 2.722 seconds. These observations
cover one shared Apple M4 running other tests concurrently. They include
REPL overhead and do not predict kernel speed or startup time.
