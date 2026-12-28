# Memory while compiling and running complete expression tests

Six complete programs used less peak resident memory in both passes after
the truth-reduction recognizer changed. The paired reductions ranged from
62.6% to 81.5%. This measures the whole command on one shared machine.
It does not isolate compiler allocations or establish a time saving.

The caller still decides at compile time whether to fuse a classifier
and a reduction. In `e8495f5` it specializes the recognizer on the whole
syntax tree and the node index. In `4c67cbd` it passes both as ordinary
arguments and searches the reduction registry with a compile-time loop.
This comparison measures both edits together.

## Observations

Peak resident set in decimal GB, rounded to three decimals. The
[raw readings](m4.csv) include bytes and process times. Pass 1 ran the
old library and then the new one in the order below. Pass 2 reversed
both the library order and the program order.

| Program under tests | Old 1 | New 1 | Old 2 | New 2 |
| --- | ---: | ---: | ---: | ---: |
| test_array_grad | 4.056 | 1.280 | 3.855 | 1.265 |
| numpy/predicate_reductions/replay | 6.579 | 1.524 | 5.516 | 1.601 |
| test_strings | 7.375 | 2.398 | 6.884 | 2.357 |
| test_array_grad_rule | 7.083 | 2.197 | 7.105 | 2.657 |
| numpy/predicates/replay | 9.140 | 1.695 | 5.514 | 1.798 |
| numpy/reductions/replay | 9.800 | 2.305 | 5.883 | 2.160 |

All 24 invocations succeeded on an Apple M4 with 32 GiB RAM, macOS
27.2.1 and Mojo 1.1.0. Other builds were active. The first pass used
local precompiled packages with the indicated source trees. The second
used fresh Git archives. Neither pass includes package precompilation
in the timed command. Test sources match the baseline except for the
call syntax needed to use the new helper. The four additional negative
assertions in the final revision ran separately from the measurement.

## Repeat one observation

From a checkout with the pinned environment, set `revision` to either
short hash in the CSV. Set `program` to a CSV path. Use a new directory
per revision and reuse its precompiled package for all six programs.

```sh
dir=$(mktemp -d)
git archive "$revision" src tests | tar -xf - -C "$dir"
if [ "$revision" = 4c67cbd ]; then
  git show e8495f5:tests/test_axis_registry.mojo |
    sed 's/_composed_truth_kind\[ast, ast.root\]()/_composed_truth_kind(ast, ast.root)/' \
    > "$dir/tests/test_axis_registry.mojo"
fi
mkdir "$dir/build"
pixi run --locked mojo precompile "$dir/src/mojj" -o "$dir/build/mojj.mojoc"
/usr/bin/time -l pixi run --locked mojo run --fp-mode contract=off \
  -I "$dir/build" -I "$dir/tests/numpy" "$dir/$program"
```

Record the macOS `maximum resident set size` field. Linux uses different
reporting units. A hosted runner needs its own measurements.

## Fold-plan compilation probe

[`fold_plans.py`](fold_plans.py) compares two source or precompiled-package
include roots using the current checkout's locked Pixi environment. It builds
four small programs. They cover a shallow control, map-only `halve of ... of halve`
chains, `sum of` those chains and a shared composition. The two chain
programs each contain 4, 12 and 28 maps. The 28-map phrase composes two 14-map groups to fit the 16-level
nesting limit. Every phrase also fits the 64-node and 512-byte limits.
The control uses one map and one sum/map phrase. The shared case uses
`modifier twice f is f of f` six times on `halve`, then sums the result.
Expanding that phrase would create 65 stages, one over the fold planner's
limit.

Preview just the control, writing generated sources and a manifest without
invoking Pixi, Mojo, or any build:

```sh
python3 tests/perf/compile-memory/fold_plans.py \
  --before /tmp/mojj-before/src --after /tmp/mojj-after/src \
  --output /tmp/fold-preview.csv --case shallow --pairs 1 --dry-run
```

Run all four paired batches on macOS with the following command.

```sh
python3 tests/perf/compile-memory/fold_plans.py \
  --before /tmp/mojj-before/src --after /tmp/mojj-after/src \
  --output /tmp/fold-results.csv --pairs 3
```

The script creates fresh, separate `MODULAR_CACHE_DIR` locations for the two
arms, builds and runs the shallow control once per arm outside the timer,
then reuses each cache throughout the measurements. It preserves OS caches.
Each pair runs baseline then candidate, reversing that order for even pairs.
Every build runs in a fresh process; later pairs can benefit from previously
compiled case inputs. Keep the first pair identifiable when interpreting
the CSV. Source generation, warmup, binary execution, and output validation
are outside the compile timer. Wall time includes the Pixi launcher;
peak RSS is the macOS `/usr/bin/time -l` reading in bytes.

Every generated program calls public `Expr.monad` on a three-element
Float64 noun constructed from a runtime argument. The script executes each
binary with `3` and `-5` and checks all output lanes or the reduced scalar
against independently computed powers of two. Result printing keeps the
calls observable. This tests successful compilation and numerical results,
not CLI latency, kernel throughput, or all optimizer fallback paths.

The sibling `fold-results.artifacts/` directory retains sources, build logs,
binaries, runtime output, isolated compiler caches, toolchain information,
and include-root hashes. Existing output paths are rejected; use a new path
for another run. Both includes must remain unchanged during measurement.
Run on an otherwise idle machine and compare paired time/RSS readings;
the script makes no performance claim from a single observation.

## Linux package jobs under x86-64 emulation

On December 23 the two jobs at `4c67cbd` completed sequentially in the same
Ubuntu 24.04 container, including the full expression programs and 71 NumPy
replays. The container had two CPUs under Docker on the M4. Times exclude
environment installation. Each row uses GNU `time -v` around the Pixi task.
Peak RSS is the maximum for an individual process, not aggregate memory use.

| Pixi task | Wall time | Peak RSS (KiB) | Exit | Cumulative cgroup OOM kills |
| --- | ---: | ---: | ---: | ---: |
| package-library-smoke | 15m52.66s | 1,893,356 | 0 | 0 |
| package-numpy-smoke | 24m45.05s | 1,979,236 | 0 | 0 |

Earlier in this environment, compiling the whole array gradient rule test
against the packaged library with `--num-threads 1` ended in signal 9 at
6,737,048 KiB. Adding `-O0` also ended in signal 9 at 6,552,144 KiB. The
cgroup's `oom_kill` count increased once per attempt. Both package jobs
above ran without these flags or any test-file subdivision.

The [hosted run at `b031d04`](https://github.com/davidmashburn/mojj/actions/runs/51236599797)
hit the package job's 30-minute limit. Its log does not establish an OOM.
Keep separate library and NumPy jobs. The two local commands together took
more than 40 minutes, and emulation does not predict hosted elapsed time.

To reproduce the local measurement, unpack a Git archive of `4c67cbd` into
a new writable directory inside the Linux amd64 image
`ghcr.io/prefix-dev/pixi:0.81.0` with `--cpus=2`. The observed image digest
was `sha256:788ae451641666e2d1f79d3dbe35392dfc7e9b394b16a3acb75c347f3badb2ab`.
Install `gcc libc6-dev python3 time` with apt, then run from the archive root.

```sh
set -e
pixi install --locked
for suite in package-library-smoke package-numpy-smoke; do
  /usr/bin/time -v pixi run --locked "$suite"
  cat /sys/fs/cgroup/memory.events
done
```
