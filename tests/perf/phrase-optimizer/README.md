# Compiled phrase optimizer benchmark

The corpus covers 71 NumPy and SciPy names expressed as 67 distinct Mojj sentences. Three compiler rules apply to 11 names and 9 distinct sentences. Vector norm and trapezoidal integration each appear under two names. The corpus and original upstream expectations are in [cases.json](cases.json).

The two final timing runs cover all 71 names on both fixtures. [Measurements and thresholds](RESULTS.md)

## Reproduce the comparison

The harness compiles the original evaluator, the current evaluator, and independent handwritten Mojo loops into one binary. Revision `9553384` plus the scientific module and exports from this checkout recreates the measured baseline.

```sh
task_phrase_baseline="$(mktemp -d)"
git archive 9553384 src | tar -x -C "$task_phrase_baseline"
cp src/mojj/scientific.mojo src/mojj/__init__.mojo "$task_phrase_baseline/src/mojj/"
python3 tests/perf/phrase-optimizer/run.py \
  --before-src "$task_phrase_baseline/src" \
  --output /tmp/mojj-phrase-optimizer --samples 24 --target-ns 5000000
```

Use a new output directory for each build. It retains both source snapshots, the generated harness and binary, the build and timing logs, raw samples, summaries, and metadata with source hashes, toolchain, flags, platform, host load, and timing. To repeat the timing on that binary, save the first run's samples, summaries, and run metadata, then run the following command.

```sh
python3 tests/perf/phrase-optimizer/run.py \
  --output /tmp/mojj-phrase-optimizer --rerun --samples 24 --target-ns 5000000
```

## What the timings include

- The small Float64 fixture uses `x=[1,4,2,8]`, `y=[2,1,3,4]`, and `a=[-0.5,0.25,0.75]`. The second fixture uses 1,024 elements per vector. Its values keep products finite and inverse-trigonometric calls in their real domains. Each sentence keeps its original literals, so `iota 4` still returns four values on either fixture.
- Both Mojj versions evaluate the compiled session sentence, including binding lookup and input copies. The handwritten loop borrows typed input lists. All three create owned noun results. Setup, compilation, CLI startup, and printing are outside the timed region.
- The controls preserve strict right-fold arithmetic, including the quadratic work of independently recomputing each prefix for cumulative sums and products. These are Mojo timing comparisons. NumPy and SciPy supply the original reference values.
- Before timing, the harness checks the controls against the original upstream fixture, then checks both evaluators against the controls at both sizes. The latter comparisons require matching dtype, rank, shape, and element values within `1e-12 * (1 + abs(expected))`. The perturbed results are checked again after timing. Mojj and the controls return integers for floor and ceiling on Float64 input. NumPy returns floating-point values on that input.
- Three warm calls precede a 32-call calibration for each method. The two retained runs target 5 ms per batch and cycle through every method order four times, for 24 samples. Independently calibrated repetition counts use complete cycles of 31 input perturbations so the three methods see the same value distribution. Inputs and outputs escape to the benchmark harness, which consumes result endpoints and length.
- Each reported ratio is the median of paired per-call time ratios within a run. The primary cutoff is 2× the handwritten time, with 1.25× as a stricter cutoff. Per-case samples, ranges, and threshold crossings are available in [results](results/).

## Separate suffix benchmark

`sum suffix` is absent from the 71-name corpus. Its standalone benchmark checks the entire 1,024-element output against a handwritten reverse scan. Across nine interleaved blocks the median times were **5.99 ms generic**, **1.73 µs optimized**, and **1.70 µs handwritten**. The median paired speedup was **3,451×**. [Raw suffix samples](suffix.csv)

```sh
pixi run mojo run --fp-mode contract=off -I src tests/perf/phrase-optimizer/suffix.mojo
```

## Square fold benchmark

The [harness](square-fold.mojo) evaluates `double of (sum of (times reflex))`.
It also multiplies the input by itself, sums the resulting vector and doubles
the scalar using the individual verbs. Before timing, it checks that the
two results have identical Float64 bits for all 17 first-element values
used by the input generator at each length.

On an Apple M4 with Mojo 1.1.0 and contraction disabled, the median time for
1,024 elements fell from **22.06 µs** at `8b631bb` to **0.60 µs** with the
square fold rule, a **36.9×** speedup for this phrase. The individual verbs
took **22.22 µs** in the new build. Each median pools nine blocks from each
of two runs. Blocks alternate which method goes first. The [raw samples](square-fold.csv)
record nanoseconds per call, including input perturbation and result
consumption. Compilation and input construction are outside the timer.
These finite inputs exercise the fast path. The NaN fallback can do extra work.

Run from the repository root. The second build corresponds to `candidate`
in the samples.

```sh
work="$(mktemp -d)"
git archive 8b631bb src | tar -x -C "$work"
bench=tests/perf/phrase-optimizer/square-fold.mojo
pixi run mojo build --fp-mode contract=off -I "$work/src" "$bench" -o "$work/before"
pixi run mojo build --fp-mode contract=off -I src "$bench" -o "$work/candidate"
"$work/before" > "$work/before-1.csv"
"$work/candidate" > "$work/candidate-1.csv"
"$work/candidate" > "$work/candidate-2.csv"
"$work/before" > "$work/before-2.csv"
```

## Whole-result compositions

The [harness](compositions.mojo) compares the same six public calls before
and after the compiler learned to recognize a mapped reduction across
parentheses. Times below are medians in microseconds per call at 65,536
Float64 elements on an Apple M4, with Mojo 1.1.0 and contraction disabled.

| Phrase | `2c2bc6d` | `ed6027d` | Before / after |
| --- | ---: | ---: | ---: |
| `sqrt of mean of square` | 92.94 | 59.24 | 1.57× |
| `sqrt of mean of (times reflex)` | 2,536.00 | 62.24 | 40.75× |
| `mean of square of (identity minus mean)` | 3,110.47 | 127.65 | 24.37× |
| `sum of (plus reflex)` | 2,600.59 | 61.97 | 41.96× |
| `sum of (times reflex) of minus` with two vectors | 2,682.35 | 65.18 | 41.16× |
| `sum of square` control | 62.24 | 59.15 | 1.05× |

The control already had a specialized loop. At length 16 its median rose
from 29.8 to 31.9 ns. At 1,024 the ratio was 1.01×. Treat small differences
cautiously. The machine was shared with other builds, timing resolution
affected calibration, and the typed controls also varied between runs.

The [972 samples](compositions.csv) include lengths 16, 1,024 and 65,536.
Each table cell pools nine blocks in each of three processes. The ratio
divides the two medians of `expr_ns_per_call`. Each process also times
independent typed steps that materialize intermediate arrays. Every block
uses complete cycles of 17 input variations, checked against those steps
by exact bit comparison before timing. The two methods alternate order.
Only zero-duration calibration attempts are retried. These measurements
include input mutation and result consumption. They exclude compilation,
the CLI, construction of the original nouns and exceptional-value replay.

Rebuild from the repository root and run each pair in alternating order.
Lines starting with `#` report checks and calibration retries. To combine
the samples, omit those lines and prefix each data row with revision and run.

```sh
work="$(mktemp -d)"
bench=tests/perf/phrase-optimizer/compositions.mojo
for revision in 2c2bc6d ed6027d; do
  mkdir "$work/$revision"
  git archive "$revision" src | tar -x -C "$work/$revision"
  pixi run mojo build --fp-mode contract=off -I "$work/$revision/src" "$bench" -o "$work/$revision/bench"
done
for run in 1 2 3; do
  if [ "$run" = 2 ]; then set -- ed6027d 2c2bc6d; else set -- 2c2bc6d ed6027d; fi
  for revision in "$@"; do
    "$work/$revision/bench" > "$work/$revision/$run.csv"
  done
done
```
