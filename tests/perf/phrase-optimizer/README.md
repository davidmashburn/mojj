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
