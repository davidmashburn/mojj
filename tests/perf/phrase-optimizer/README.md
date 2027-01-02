# Compiled phrase optimizer benchmark

Jump to the [six composed reductions](#whole-result-compositions) for a comparison with the evaluator at `bf29703`.

## Historical 71-name corpus

The corpus covers 71 NumPy and SciPy names expressed as 67 distinct Mojj sentences. At the time of the measurements, three compiler rules applied to 11 names and 9 distinct sentences. Vector norm and trapezoidal integration each appear under two names. The corpus and original upstream expectations are in [cases.json](cases.json).

The two final timing runs cover all 71 names on both fixtures. [Measurements and thresholds](RESULTS.md)

### Run the historical corpus

Use the archived evaluator for this corpus. For example, the `numpy.sign`
case uses `times x`, which now returns its input. The original harness and
cases are available at `f436f51`. This recipe pairs that evaluator with
`9553384` plus two modules from `f436f51`. Both pass the original fixture
checks. Some module hashes differ from the [measured
sources](results/manifest.json), so this produces a fresh comparison.

Run from the repository root. Keeping both archives under `build` lets
the runner find the enclosing Pixi environment. Its recorded Git HEAD
identifies the enclosing checkout. The file hashes identify the inputs.

```sh
mkdir -p build
work="$(mktemp -d "$PWD/build/mojj-corpus.XXXXXXXX")"
mkdir "$work/before" "$work/after"
git archive 9553384 src | tar -x -C "$work/before"
git archive f436f51 src tests/perf/phrase-optimizer | tar -x -C "$work/after"
cp "$work/after/src/mojj/scientific.mojo" "$work/after/src/mojj/__init__.mojo" "$work/before/src/mojj/"
python3 "$work/after/tests/perf/phrase-optimizer/run.py" \
  --before-src "$work/before/src" --output "$work/results" \
  --samples 24 --target-ns 5000000
```

The results directory holds both source snapshots, generated harness,
binary, logs, raw samples, summaries and metadata. To time that binary
again, save the first run's samples, summaries and run metadata before
reusing the directory.

```sh
python3 "$work/after/tests/perf/phrase-optimizer/run.py" \
  --output "$work/results" --rerun --samples 24 --target-ns 5000000
```

### What the timings include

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

Run from the repository root. Revision `2c2bc6d` corresponds to `candidate`
in the samples.

```sh
work="$(mktemp -d)"
mkdir "$work/base" "$work/new"
git archive 8b631bb src | tar -x -C "$work/base"
git archive 2c2bc6d src | tar -x -C "$work/new"
bench=tests/perf/phrase-optimizer/square-fold.mojo
pixi run mojo build --fp-mode contract=off -I "$work/base/src" "$bench" -o "$work/before"
pixi run mojo build --fp-mode contract=off -I "$work/new/src" "$bench" -o "$work/candidate"
"$work/before" > "$work/before-1.csv"
"$work/candidate" > "$work/candidate-1.csv"
"$work/candidate" > "$work/candidate-2.csv"
"$work/before" > "$work/before-2.csv"
```

## Whole-result compositions

The [harness](compositions.mojo) times six public `Expr` calls on finite
Float64 vectors. In both comparisons the times are median microseconds
per call at 65,536 elements on an Apple M4 with Mojo 1.1.0 and contraction
disabled.

### Cumulative change

The two ways of writing root mean square now take about the same time.
At `bf29703` the reflex spelling took over 28 times as long as the one
using `square`. This comparison includes all changes through `0de2a65`.

| Phrase | `bf29703` | `0de2a65` | Before / after |
| --- | ---: | ---: | ---: |
| `sqrt of mean of square` | 106.00 | 69.41 | 1.53× |
| `sqrt of mean of (times reflex)` | 3,014.76 | 69.53 | 43.36× |
| `mean of square of (identity minus mean)` | 3,108.59 | 142.88 | 21.76× |
| `sum of (plus reflex)` | 4,468.47 | 77.82 | 57.42× |
| `sum of (times reflex) of minus` with two vectors | 7,624.88 | 81.65 | 93.39× |
| `sum of square` control | 69.53 | 74.00 | 0.94× |

All five improved phrases ran faster in each of three process pairs at
each length. For the already specialized control, the pooled median rose
here and at length 16. At 65,536 the three pair ratios ranged from 0.89×
to 1.14× on a busy machine. The direction of that small change is uncertain.
A separate untimed check compared the two revisions directly. All 306
results matched bit for bit across six phrases, three lengths and 17 inputs.
[Timing samples](integrated.csv.gz) · [Result bits by revision](composition-bits.csv.gz)

### Matching across parentheses

This earlier comparison isolates the stage that taught the compiler to
recognize mapped reductions across parentheses.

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

[Raw samples for this stage](compositions.csv)

### Method and reproduction

Each comparison has 972 samples covering lengths 16, 1,024 and 65,536.
Each table cell pools nine blocks in each of three processes. The ratio
divides the two medians of `expr_ns_per_call`. Each process also times
independent typed steps that materialize intermediate arrays. Every block
uses complete cycles of 17 input variations, checked against those steps
by exact bit comparison before timing. The two methods alternate order.
Only zero-duration calibration attempts are retried. These measurements
include input mutation and result consumption. They exclude compilation,
the CLI, construction of the original nouns and exceptional-value replay.

Run from the repository root. For the earlier comparison set
`before=2c2bc6d` and `after=ed6027d`.
Lines starting with `#` report checks and calibration retries. To combine
the samples, omit those lines and prefix each data row with revision and run.

```sh
work="$(mktemp -d)"
bench=tests/perf/phrase-optimizer/compositions.mojo
before=bf29703
after=0de2a65
for revision in "$before" "$after"; do
  mkdir "$work/$revision"
  git archive "$revision" src | tar -x -C "$work/$revision"
  pixi run mojo build --fp-mode contract=off -I "$work/$revision/src" "$bench" -o "$work/$revision/bench"
done
for run in 1 2 3; do
  if [ "$run" = 2 ]; then set -- "$after" "$before"; else set -- "$before" "$after"; fi
  for revision in "$@"; do
    "$work/$revision/bench" > "$work/$revision/$run.csv"
  done
done
```

### Compare result bits

For the separate check, keep the two source archives above and copy
`compositions.mojo` to `"$work/probe.mojo"`. In the copy, end `run` after
the `# bitcheck` line, omitting calibration and timing. Add this line just
after `assert_equal` in the `for variant` loop, with the same indentation.

```mojo
print("# value", name, n, variant, bitcast[DType.uint64](actual), sep=",")
```

Each file should contain 306 value lines. The last field records the
Float64 bits as an unsigned 64-bit integer. An empty diff means the two
revisions agreed on every variation.

```sh
for revision in "$before" "$after"; do
  pixi run mojo run --fp-mode contract=off -I "$work/$revision/src" "$work/probe.mojo" > "$work/$revision/probe.csv"
  grep -c '^# value,' "$work/$revision/probe.csv"
done
diff -u "$work/$before/probe.csv" "$work/$after/probe.csv"
```

## Ordered maps before NumPy reductions

The [paired benchmark](pairwise.mojo) compares `d5a2666` and `becc4d1` on
an Apple M4 with Mojo 1.1.0 and contraction disabled. These are nanoseconds
per public `Expr.monad` call with 65,536 Float64 values. A ratio above one
favors the new evaluator. The range shows the five paired ratios.

| Phrase or input | Before | After | Before / after | Range |
| --- | ---: | ---: | ---: | ---: |
| `sqrt of numpy.mean of square of halve` | 750,882 | 20,993 | 35.77 | 30.65–35.79 |
| `numpy.sum of square of double` | 35,000 | 18,843 | 1.86 | 1.48–1.86 |
| `numpy.sum of numpy.absolute of divide` | 48,314 | 20,500 | 2.36 | 1.88–2.36 |
| `numpy.sum of square` (existing fast path) | 14,020 | 12,665 | 1.11 | 0.88–1.14 |
| Square of double with conflicting NaNs | 127,824 | 132,353 | 0.97 | 0.81–0.97 |

The first three improved in every round. The last case was slower in every
round. When NaNs disagree the evaluator must replay the original computation
to preserve the selected bits. The unchanged control varied in both
directions. Other compilations were running on the same machine, so treat
small differences and the precise ratios cautiously.

Each process measures nine batches per phrase and size after calibration.
Calls vary both endpoints through 17 input pairs and consume the result.
The timings include those input writes. Each column reports the median of
five process medians. Process order alternates each round. The checker
compares all 255 result keys (5 cases × 3 lengths × 17 variants) in every
process, including the NaN bits, and checks for missing or duplicate samples.
Agreement between these revisions is a regression check. The
[reference tests](../../test_composed_folds.mojo) separately compare
optimized execution with the written expressions.

Run `python3 tests/perf/phrase-optimizer/pairwise.py` to check the
[recorded samples](pairwise.csv.gz) and print all three lengths. The CSV
rows start with revision, round, record type, case and length. A bits row
ends with variant and unsigned bits. A time row ends with block, repetitions
and nanoseconds per call. To repeat the measurement from the repository root
in Bash, use a fresh directory and the pinned Pixi environment.

```bash
set -e
work="$(mktemp -d)"
bench=tests/perf/phrase-optimizer
for rev in d5a2666 becc4d1; do
  mkdir "$work/$rev"
  git archive "$rev" src | tar -x -C "$work/$rev"
  pixi run mojo build --fp-mode contract=off -I "$work/$rev/src" \
    "$bench/pairwise.mojo" -o "$work/$rev/bench"
done
for run in 0 1 2 3 4; do
  revs=(d5a2666 becc4d1)
  if ((run % 2)); then revs=(becc4d1 d5a2666); fi
  for rev in "${revs[@]}"; do
    "$work/$rev/bench" > "$work/$rev/$run.csv"
  done
done
python3 "$bench/pairwise.py" "$work"
```

## Checked scientific phrases

How much does recognizing a phrase save compared with evaluating its
definition literally? [This benchmark](recipes.mojo) runs both versions
in the same executable. Both use the same source tree at `17558b0`. One
version sets `optimize=False` recursively. This comparison includes every
optimization available to the expression, including the fused count.
It cannot isolate a single rule or measure a change between releases.

| Float64 vector length | Finiteness mask | Count negative infinities | Sigmoid |
| ---: | ---: | ---: | ---: |
| 16 | 8.27× | 72.35× | 8.14× |
| 1,024 | 90.24× | 52.82× | 6.38× |
| 65,536 | 91.69× | 48.49× | 9.31× |

Each cell is the median of ten paired ratios of written to optimized
nanoseconds per call in [the raw timings](recipes.csv). The optimized path
won all 90 pairs on this Apple M4 with other compilation work running.
The figures describe this machine and workload. The positive-infinity
recipe has correctness coverage only.

Before timing each case, the harness checks shape, dtype and every result
atom on 34 calls covering 18 distinct inputs, including exact Float64 bits. Each timed loop
cycles the first element between finite values and negative infinity.
Blocks alternate which version runs first. Rebuild from the repository
root with the pinned toolchain.

```sh
pixi run mojo run --fp-mode contract=off -I src -I tests tests/perf/phrase-optimizer/recipes.mojo
```

## Checked reductions

The [same harness](recipes.mojo) with `--reductions` compares the written
expression (`optimize=False`) with its optimized execution at `a10b532`.
Each cell gives the median of ten paired ratios of written to optimized
time per call. Above 1× favors the optimized path.

| Float64 vector | 16 | 1,024 | 65,536 |
| --- | ---: | ---: | ---: |
| Any, mixed | 9.38× | 23.58× | 1,124.46× |
| Any, full scan | 6.33× | 1.59× | 1.42× |
| All, mixed | 5.96× | 13.55× | 650.36× |
| All, full scan | 6.13× | 1.62× | 1.45× |
| Nonzero count via double logical negation | 10.29× | 2.25× | 1.92× |
| Sum of `numpy.isfinite` | 8.26× | 1.66× | 1.44× |
| Sum of `numpy.isinf nor numpy.isnan` | 56.13× | 47.11× | 46.65× |
| Maximum minus minimum | 3.30× | 2.11× | 1.95× |
| Square root of variance | 1.24× | 1.00× | 1.00× |

For **any** and **all**, the written forms use De Morgan's laws. Even
when the reduction can stop early, the written inner negation builds a
full mask. The optimized mixed cases can stop at the first or second
atom for any and by the 27th atom for all when the vector is long enough.
For full scans only the last atom varies. All preceding atoms are zero
for any and one for all, so the answer requires visiting the entire input.

Both finiteness sums can count directly. Their written baselines differ
because the fork first builds two masks and combines them. The 46.65×
ratio therefore compares the whole fork and sum with the direct count.
It does not measure the incremental benefit of fusing a single mask.

The optimized path won 259 of [270 pairs](reductions.csv). Range won
8 of 10 pairs at 65,536. Standard deviation won 7 of 10 at 1,024 and
4 of 10 at 65,536, giving no clear improvement at those lengths. These
are observations from one process on an Apple M4 running macOS 27.2.1,
Mojo 1.1.0 (8189361e), with other compilation work running.

Before timing each case, 34 checks compare 17 different finite values
alternating with negative infinity. Half of the timed inputs therefore
give NaN for standard deviation and positive infinity for range.
The harness alternates execution order across blocks, changing one input
per call as above. Mixed any/all use at least 4,096 calls per block so
early exits remain measurable. Other cases use at least 16. To reproduce
from the repository root, run

```sh
work=$(mktemp -d)
pixi run mojo build --fp-mode contract=off -I src -I tests \
  tests/perf/phrase-optimizer/recipes.mojo -o "$work/recipes"
"$work/recipes" --reductions
```

## Adjacent panel areas

The written fork adds each sample to its predecessor, then halves
the sums. The compiler recognizes both consumers. Here are the median
ratios of written time to optimized time in [ten paired blocks per
cell](panels.csv), including the finite-input scan.

| Consumer | 16 samples | 1,024 samples | 65,536 samples |
| --- | ---: | ---: | ---: |
| Total area | 12.84× | 52.25× | 58.35× |
| Cumulative area | 9.66× | 12.12× | 12.76× |

All 60 pairs favored the native implementation. Each case checks
34 calls for exact agreement before timing, cycling through 17 finite
values at one position. The same cycle runs during timing. Each block
alternates which implementation runs first. These measurements cover
one process on an Apple M4 with macOS 27.3 and Mojo 1.1.0 (8189361e)
while other builds were active. The ratios describe these inputs and
exclude compilation. For the error and fallback cases, see the
[recipe tests](../../test_recipes.mojo).

Use the build command above and run `"$work/recipes" --panels`.

## Left insertion

For sorted Int64 rows and a vector of keys, the written phrase counts
the rows strictly below each key. The optimized call checks ascending
order once, then uses binary search. The scan is included in the timings.

| Rows | Keys | Median written / optimized |
| ---: | ---: | ---: |
| 8 | 8 | 107× |
| 128 | 1 | 282× |
| 128 | 8 | 709× |
| 128 | 128 | 1,569× |

All [40 paired blocks](insertion.csv) favored the optimized call. Each
row value occurs twice. The first key changes on each call, and every
timed input is checked for exact agreement before measurement. Blocks
alternate which version runs first. These are medians of ten paired
ratios per size, from one process on an Apple M4 with macOS 27.3 and
Mojo 1.1.0 (8189361e) during concurrent builds. Short optimized blocks
took as little as tens of microseconds, so timer granularity and
scheduling can move the ratios. This measures warm evaluation only.
It does not measure compilation, unsorted inputs or other dtypes.

```sh
pixi run mojo run --fp-mode contract=off -I src -I tests tests/perf/phrase-optimizer/insertion.mojo
```

## Maximum from minimum

The written phrase negates both inputs, takes the minimum, then
negates the result. The recipe calls `numpy.maximum` once. Each cell
below is the median of ten paired ratios of written to optimized time
for a square Float64 result.

| Inputs | 4 × 4 | 32 × 32 | 256 × 256 |
| --- | ---: | ---: | ---: |
| Two squares | 2.78× | 1.67× | 1.75× |
| Column and row | 2.75× | 1.39× | 1.24× |

The optimized call was faster in [54 of 60 pairs](maximum.csv).
Each block switches which implementation runs first. Before timing,
the harness checks the optimized and native results against the written
phrase on all 17 input variations. Timings include mutating both inputs
and consuming the result, and exclude compilation. Concurrent builds
on the Apple M4 made individual timings noisy, especially for the
larger broadcast. These are observations for the measured sizes.

```sh
pixi run mojo run --fp-mode contract=off -I src -I tests tests/perf/phrase-optimizer/maximum.mojo
```

## Taking atoms by flat position

`right gather (ravel of left)` forms a flat copy of the input as a
Mojj noun before selecting atoms. The `numpy.take` recipe reads from
the source directly. With a fixed eight queries, the written phrase
still copies the whole input. The full permutation also grows the
output with the input.

| Indices | 4 × 4 | 32 × 32 | 256 × 256 |
| --- | ---: | ---: | ---: |
| Eight queries | 2.98× | 3.15× | 56.52× |
| Full permutation | 2.70× | 6.89× | 4.24× |

Each number is the median of ten paired ratios of written to optimized
time. The recipe was faster in [all 60 pairs](flat_take.csv). The
harness alternates which implementation goes first, mutates the source
and consumes the result. Before timing it checks both paths against
independent bit patterns for 34 input variations, including signed
zeros and NaNs. These measurements exclude compilation. Other builds
were active on the Apple M4, so individual ratios can vary.

```sh
pixi run mojo run --fp-mode contract=off -I src -I tests tests/perf/phrase-optimizer/flat_take.mojo
```

## Copying rows by count

For each output row, the [written phrase](../../trials/primitive-basis/copy-gather.md)
compares its position with every cumulative count. The recipe emits
each input row as many times as requested. The comparison table grows
with both the input and output heights.

| Output | 4 × 8 input | 16 × 8 input | 64 × 8 input |
| --- | ---: | ---: | ---: |
| Three or four rows | 6.74× | 20.69× | 93.38× |
| About 1.5 times the input height | 6.18× | 15.52× | 60.17× |

Each cell gives the median of ten paired ratios of written to optimized
time. The recipe was faster in [all 60 pairs](copy_items.csv). The
two paths alternate first place in the timing order. Each block cycles
through ten combinations of the first count and the first Float64 atom.
Before timing, the harness checks the written phrase, native copy and
optimized phrase against independent row repetition by raw bits, including
both zero signs, NaN payloads and an all-zero count vector. The short
timing blocks include mutation and result consumption. They exclude
compilation. Other builds were active on the Apple M4.

```sh
pixi run mojo run --fp-mode contract=off -I src tests/perf/phrase-optimizer/copy_items.mojo
```

## Reversing leading items

The [leading reversal benchmark](leading_reverse.mojo) compares the
[signed iota and gather phrase](../../trials/primitive-basis/reverse-leading.mojj)
with and without the recipe, and with a direct call to `ReverseRotate.monad`.
The recipe skips the index grid. The table shows median paired time
ratios on an Apple M4. A ratio above one favors the recipe.

| Input | Pairs | Written / recipe | Native / recipe |
| --- | ---: | ---: | ---: |
| Scalar | 18 | 121.34× | 0.89× |
| Empty | 90 | 22.11× | 0.94× |
| 1 to 12 atoms | 144 | 8.79× | 0.98× |
| 32,768 atoms | 144 | 2.73× | 1.00× |

The recipe beat the written phrase in [all 396 pairs](leading_reverse.csv).
Each of 22 shapes and three dtypes used all six execution orders. Each
method calibrated its own repetition count. All batches reached two
milliseconds. The timings include changing nonempty inputs and consuming
the result. Compilation and checks of dtype, shape and every atom's
bits are outside the timed loop. The scalar figures include the cost of
building a one-element grid in the written phrase.

```sh
pixi run mojo run --fp-mode contract=off -I src tests/perf/phrase-optimizer/leading_reverse.mojo
```

## Reversing all axes

For `shape reshape (reverse of ravel)`, the native implementation can
copy the data once and swap opposite atoms. The written phrase also
materializes a flat list and reconstructs the original shape.

| Float64 atoms | Rank 1 | Rank 2 | Rank 3 | Rank 4 |
| ---: | ---: | ---: | ---: | ---: |
| 16 | 7.41× | 6.53× | 6.27× | 6.68× |
| 1,024 | 29.89× | 28.08× | 27.41× | 27.79× |
| 65,536 | 31.93× | 32.00× | 31.88× | 31.82× |

Each entry is the median of nine paired written-to-optimized time
ratios. The optimized phrase was faster in [all 108 pairs](flip_all.csv).
Median native-to-optimized ratios were within 1% of one on these inputs.
Each path runs first three times per shape. The harness verifies all 17
input states against reversed Float64 bits before timing, including
signed zeros and distinct NaN payloads. Times include the input mutation
and reading the first output atom. They exclude compilation.

```sh
pixi run mojo run --fp-mode contract=off -I src tests/perf/phrase-optimizer/flip_all.mojo
```

## Seeded integer folds and scans

The written sum and product flatten the input, promote Bool to Int64,
append the identity and reduce. Applying this to every prefix repeats
work. The checked implementation accumulates each prefix in one pass.

| Operation | Input | Scalar | 1 atom vector | 8 atoms | 32 atoms | 256 atoms |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| sum | Bool | 66.43× | 59.25× | 65.08× | 77.45× | 76.20× |
| sum | Int64 | 79.43× | 57.53× | 65.40× | 76.98× | 74.94× |
| prod | Bool | 68.70× | 54.20× | 65.58× | 76.90× | 75.98× |
| prod | Int64 | 76.62× | 59.42× | 67.99× | 76.30× | 70.80× |
| cumsum | Bool | 12.73× | 8.78× | 66.08× | 372.06× | 5,095.75× |
| cumsum | Int64 | 11.57× | 8.34× | 63.52× | 369.04× | 5,865.37× |
| cumprod | Bool | 12.18× | 8.37× | 65.16× | 365.86× | 5,106.80× |
| cumprod | Int64 | 12.00× | 8.46× | 62.80× | 357.71× | 5,790.02× |

Each cell is the median of six paired written-to-compiled time ratios
on an Apple M4. The compiled phrase won [all 336 pairs](seeded_scans.csv),
including lengths 2 and 128. Direct native calls retained an advantage
on folds. Across lengths, the median native-to-compiled ratio for each
operation and dtype ranged from 0.79 to 0.83 for folds and 0.98 to 1.00
for scans. These are local measurements with other builds on the machine.

Each path runs first twice per shape and calibrates separately toward
two milliseconds per batch, always completing whole mutation cycles.
Timings include changing an input and reading the scalar or last prefix.
Compilation and checks against an independent unsigned wrapping loop
are excluded. The checks include empty vectors, dtype, shape, overflow
and every intermediate prefix.

```sh
pixi run mojo run --fp-mode contract=off -I src tests/perf/phrase-optimizer/seeded_scans.mojo
```

## Angle conversions

The [bound multiplication benchmark](angles.mojo) compares each written
phrase, its compiled recipe and the corresponding native angle conversion.
Each cell gives the median written time divided by compiled time within
nine paired blocks on an Apple M4.

| Conversion | Scalar | 16 | 32 × 32 | 16 × 64 × 64 |
| --- | ---: | ---: | ---: | ---: |
| Degrees to radians | 1.50× | 7.88× | 39.59× | 72.81× |
| Radians to degrees | 1.49× | 7.71× | 40.44× | 70.41× |

The compiled phrase won [all 54 array pairs and 17 of 18 scalar
pairs](angles.csv). The slowest scalar pair measured 0.62×. Across these
eight cases, median native-to-compiled ratios ranged from 0.99 to 1.07.
These measurements cover this machine and toolchain only.

The three paths rotate through each position three times. Each batch
runs for at least two milliseconds and completes whole cycles of 17
mutations. Timing includes changing the input and reading the first
output atom. Compilation, setup and comparisons of dtype, shape and
all result bits (including exceptional inputs) are outside the timer.

```sh
pixi run mojo run --fp-mode contract=off -I src -I tests tests/perf/phrase-optimizer/angles.mojo
```

## Ravel after itemize

The [benchmark](ravel_itemize.mojo) times `ravel of laminate` as written,
with the recipe enabled, and as a native call to `ravel`. Each cell is
the median of six paired ratios of written to compiled time on an Apple M4.

| Dtype | 16 | 32 × 32 | 4096 × 4 | 16384 × 4 | 4 × 32 × 32 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Int64 | 3.44× | 2.25× | 2.86× | 2.05× | 1.94× |
| Bool | 3.12× | 2.61× | 1.96× | 3.22× | 2.44× |
| Float64 | 3.29× | 2.31× | 2.96× | 2.04× | 1.93× |

The recipe won [all 90 pairs](ravel_itemize.csv). Median native time
divided by compiled time ranged from 0.97 to 1.03 across these cases.
Scalars stay on the written path and are outside this comparison.

Each case uses all six method orders. Batches run for at least two
milliseconds and include whole cycles of 17 mutations, the call and
reading the result. Setup, compilation and exact checks of shape, dtype
and atom bits are untimed. The checks include empty arrays and Float64
NaN payloads.

```sh
pixi run mojo run --fp-mode contract=off -I src tests/perf/phrase-optimizer/ravel_itemize.mojo
```

## Recipe lookup during lowering

The [lowering benchmark](recipe_lowering.mojo) passes pre-parsed trees
through the runtime optimizer. The cache keeps a candidate's parsed pattern
and stages for one lowering pass. It helped on repeated matches and on
near misses that reused a first word. For a single match the extra storage
cost more than parsing the pattern once.

| Case | Median time without cache / with cache | Range |
| --- | ---: | ---: |
| `single_hit` | 0.92× | 0.78–1.00× |
| `repeated_hits` | 2.44× | 1.78–2.48× |
| `same_head_miss` | 2.69× | 1.90–2.73× |
| `colliding_head_miss` | 3.91× | 2.99–4.26× |
| `many_matches` | 1.47× | 1.14–1.56× |
| `no_candidate` | 1.05× | 0.84–1.10× |
| `no_candidate_chain` | 1.04× | 0.82–1.22× |
| `composition_hits` | 2.57× | 2.18–3.34× |
| `shared_no_candidate` | 1.12× | 0.93–1.34× |
| `shared_same_head_miss` | 1.74× | 1.53–2.27× |
| `shared_hits` | 1.72× | 1.62–2.42× |

[Raw measurements](recipe_lowering.csv) cover four paired runs on an
Apple M4. Each run uses the median of eight blocks of 256 lowerings for
each case. Each table row summarizes the four ratios of paired medians.
Source sizes, stage counts, output sizes and structural digests matched
between builds. Shared branches represent 65,536 stages within the
parser's depth and node limits.

To repeat, build the same driver twice using the `src` directories from
`3f90e6f` (A) and `bc79a9a` (B). Run the binaries in order AB BA BA AB,
saving each CSV separately.

```sh
pixi run mojo build -I "$source_root" tests/perf/phrase-optimizer/recipe_lowering.mojo -o "$binary"
```

The timer includes moving inputs and retaining outputs in reserved lists.
It excludes parsing the input, checking results and destroying outputs.
This measures runtime lowering alone. The benchmark cannot establish a
change in compilation time, interactive latency or noun evaluation.

## Looking deeper into shared expressions

The same [driver](recipe_lowering.mojo) compares the four-level search
in `df06f68` with the deeper search, node budget and repeated-miss cache
in `bf7e4af`. The four shared cases double a two-stage verb 15 times.
Only `shared_crossing` puts `numpy.sqrt` next to `numpy.var` across
the join between copies. In `shared_hits` the two words already form a
recipe inside each copy, so the compiler can skip repeated misses at
the joins.

| Case | Median time before / after | Range |
| --- | ---: | ---: |
| `single_hit` | 1.10× | 0.98–1.10× |
| `repeated_hits` | 1.10× | 1.01–1.17× |
| `same_head_miss` | 1.11× | 1.01–1.17× |
| `colliding_head_miss` | 1.09× | 1.01–1.18× |
| `many_matches` | 1.07× | 1.00–1.19× |
| `no_candidate` | 1.08× | 1.02–1.31× |
| `no_candidate_chain` | 1.06× | 1.03–1.21× |
| `composition_hits` | 1.11× | 1.01–1.24× |
| `shared_no_candidate` | 4.19× | 3.84–4.92× |
| `shared_same_head_miss` | 2.70× | 2.42–3.23× |
| `shared_hits` | 2.73× | 2.53–3.10× |
| `shared_crossing` | 1.10× | 0.99–1.20× |

[Raw measurements](recipe_depth.csv) use the same Apple M4, build
commands and AB BA BA AB order as above. Each ratio compares two
medians of eight blocks of 256 lowerings. Small differences also appear
on controls without any composition joins. Only the three repeated
miss cases show an effect clearly larger than those differences.

Every shared result still represents 65,536 stages. Only
`shared_crossing` changed its structural digest. Its output grew from
28 to 61 nodes excluding the sentinel. The [stage-order check](../../trials/lean-rewrite-checks/check_spans.mojo)
compares all the original stage IDs independently of the digest.
These timings cover runtime lowering of parsed trees. They exclude
parsing, Mojo compilation and execution of the resulting phrase.

## Maximum reductions from minimum

The [driver](extrema_lanes.mojo) compares two negations around `numpy.min`
or `numpy.nanmin` with a single `numpy.max` or `numpy.nanmax` call. It
checks the written phrase, optimized phrase and named word bit for bit
before timing, including signed zero and NaN payloads. Inputs cover
scalars, vectors, rows and columns with finite, mixed and all-NaN data.

On an Apple M4 running the library at `72eb923`, the median ratio of
written to optimized time across six pairs exceeded one in all 58 cases.
The median of those 58 ratios was 2.24×.
The [348 pairs](extrema_lanes.csv) alternate which mode runs first. Each
block uses whole cycles of 17 input changes. The timer includes changing
the input, evaluating the phrase and consuming and dropping its result.

Treat the short timings with care. In 54 pairs at least one mode fell
short of the 2 ms target at the repetition cap. In particular, the mixed
and all-NaN vectors start with a NaN. The native maximum can return on
the first atom while the written phrase negates the whole input first.
Those ratios depend heavily on NaN position. The machine was shared
with other work during the run.

```sh
pixi run mojo run --fp-mode contract=off -I src tests/perf/phrase-optimizer/extrema_lanes.mojo
```

## Selecting the first or last item

The [driver](item_edges.mojo) times the written gather after take and the
compiler's selection of `head` or `tail`. It checks both paths and the
native word against the expected shape and atom bits before timing.
A vector yields a scalar. In a higher-rank array, the atoms of one item
are contiguous. An empty leading axis yields one zero-filled item, and
an item with a zero axis contains no atoms.

On a shared Apple M4, the median written time divided by optimized time
was greater than one in all 52 cases in both runs. The table reports
the median of the per-case medians of six paired ratios. The
[earlier run](item_edges_before.csv) used `42b1505`, where the native
word still sliced and reshaped. The [second run](item_edges.csv) used
direct indexing or a single block copy. Compare the two modes within
each run. The runs were separate and machine load could change.

| Input | Cases | Slice and reshape | Direct selection |
| --- | ---: | ---: | ---: |
| Scalars | 4 | 21.68× | 22.77× |
| Nonempty vectors | 12 | 1.37× | 19.30× |
| Empty arrays | 16 | 1.32× | 3.53× |
| Small matrices and cubes | 12 | 1.58× | 3.62× |
| Matrices with 1,024 or 16,384 columns | 8 | 19.59× | 41.65× |
| All cases | 52 | 1.45× | 4.61× |

Each run contains 312 pairs with alternating order and equal repetition
counts within each pair. Both modes reached 2 ms in every pair. Timing
includes varying the first selected atom through 17 bit patterns, calling
the phrase and consuming the result. Empty inputs stay fixed. The two
storage types are Int64 and Float64.

```sh
pixi run mojo run --fp-mode contract=off -I src tests/perf/phrase-optimizer/item_edges.mojo
```

## Softplus from log-sigmoid

Negating both the input and output of `scipy.special.log_expit` gives
`scipy.special.softplus`. The [driver](softplus.mojo) checks the written
phrase, compiled phrase and direct typed call before timing. It compares
Float64 bits on 56 scalar inputs and their vector and matrix forms,
including subnormals, infinities and signed quiet and signaling NaNs.
This checks agreement between implementations that share the same
scalar calculation. It gives no independent accuracy bound.

On a shared Apple M4, the median written-to-compiled time ratio exceeded
one for all 21 cases. The median across cases was 1.30×. The corresponding
compiled-to-direct ratio was 1.00×, rounded to two decimals. The
[measurements](softplus.csv) include nine blocks per case. Each block
rotates the order of the three calls. Each mode uses whole cycles of 17
mutations and reached the 2 ms target. Timing includes changing the first
atom and consuming the result. For an empty matrix, the varying quantity
is the column count.

| Input | Median written time / compiled time |
| --- | ---: |
| Scalar | 1.99× |
| Vector of 16 | 2.09× |
| Vector of 1,024 | 1.23× |
| 32 × 32 | 1.30× |
| 256 × 256 | 1.18× |
| Empty matrix | 2.99× |

Each nonempty row summarizes four regions centered at 0, −700, −736
and 700. Each region contributes the median of its nine paired ratios.
The negative inputs exercise both normal and subnormal results.

```sh
pixi run mojo run --fp-mode contract=off -I src tests/perf/phrase-optimizer/softplus.mojo
```

## Squaring by self-multiplication

For one numeric argument, the compiler can evaluate `numpy.multiply reflex`
with `numpy.square`. The [driver](multiply_reflex.mojo) checks the compiled
and written expressions and the direct call against per-atom expectations.
These include wrapping integer products, signed zero, subnormals and NaN
payloads. Bool keeps the written self-AND, with direct multiplication as
its control. Empty arrays and scalars are checked outside the timing loop.

Each cell gives the median of six paired ratios of written time to compiled
time on a shared Apple M4 at `92d3d1a`. The two numbers use the
[default mode](multiply_reflex_default.csv) and
[contraction disabled](multiply_reflex.csv), respectively.

| Input | Int64 | Float64 | Bool |
| --- | ---: | ---: | ---: |
| Vector of 16 | 3.15× / 3.38× | 3.59× / 4.16× | 0.97× / 0.96× |
| 32 × 32 | 2.55× / 2.75× | 5.04× / 4.82× | 1.00× / 0.96× |
| Vector of 65,536 | 2.39× / 2.13× | 7.71× / 7.64× | 1.02× / 1.08× |

All numeric blocks favored the shortcut. The Bool blocks varied in both
directions. Each case covers all six orders of the three methods. Batches
include varying the first atom and consuming the result. All 324 batches
completed whole mutation cycles and reached the 2 ms target.

```sh
pixi run mojo run -I src tests/perf/phrase-optimizer/multiply_reflex.mojo
pixi run mojo run --fp-mode contract=off -I src tests/perf/phrase-optimizer/multiply_reflex.mojo
```

## Joining two arrays

The [join driver](join_bodies.mojo) compares each written expression,
its optimized form and a direct call. Before timing, it compares storage
including inactive slots and Float64 bits. Untimed controls cover signed
zero, NaN payloads, empty arrays and a mismatched empty frame.

The [8,640 batches](join_bodies.csv.gz) come from a shared Apple M4 with
contraction disabled. A is `b410917` and B is `d72f09d`, which shares
scalar pairing across append, stitch and laminate. Four pairs of fresh
processes ran in order AB, BA, BA, AB. Each case uses all six method
orders per process. Each batch reached 2 ms and includes whole cycles
of varying the left input, consuming the result and dropping it.

| Operation | Written / optimized in B | Scalar optimized A / B, Bool | Float64 | Int64 |
| --- | ---: | ---: | ---: | ---: |
| Stitch | 3.42× | 2.79× | 2.49× | 2.92× |
| Laminate | 4.25× | 2.16× | 2.06× | 2.34× |

Pair nanoseconds per call by case, run and block. The first column takes
the median of each case's 24 ratios, then the median across 30 cases.
The last three columns compare the two builds on scalar pairs only,
using the median of 24 ratios per type. In B, scalar stitch keeps the
written rank path. Its written / optimized ratios of 0.96–0.97× show
no speedup within that build. All 27 other stitch cases and all 30
laminate cases favored the optimized expression by their medians.

For these historical timings, use the driver from `a187636` with each
revision's source tree. The current laminate phrase uses reshape to build
the leading axis. Build once per revision and save each invocation's
stdout separately.

```sh
pixi run mojo build --fp-mode contract=off -I src tests/perf/phrase-optimizer/join_bodies.mojo -o /tmp/join_bodies
/tmp/join_bodies
```

## Comparison masks and counting infinities

The [driver](classifier_bodies.mojo) checks the written and optimized
expressions against direct predicates, including signed zeros, signaling
NaNs, integer limits and empty shapes. The [4,896 batches](classifier_bodies.csv.gz)
compare A (`56a65a8`) with B (`d9dc838`) on a shared Apple M4 with contraction
disabled. Each revision ran twice in order AB, BA. Each process times
whole mutation cycles, including consuming and dropping the result.
All samples reached 2 ms.

| Expression | Optimized A / B | Written / optimized in B | Optimized / direct in B |
| --- | ---: | ---: | ---: |
| `equal bind _` | 43.32× | 33.96× | 1.01× |
| `equal bind __` | 35.41× | 33.55× | 1.01× |
| `equal bind 0` | 33.93× | 32.08× | 1.00× |
| `unequal reflex` | 36.09× | 63.51× | 1.03× |
| `numpy.isposinf or numpy.isneginf` | 34.12× | 252.83× | 1.00× |
| `numpy.sum` of the previous expression | 53.73× | 308.45× | — |

Pair nanoseconds per call by case, process pair and block. Take each
case's median of 12 ratios, then the median across the 12 combinations
of dtype and shape. The written column disables optimization recursively.
The direct fold serves only as an untimed check.

B was faster by the first measure in 69 of 72 cases. Scalar `unequal reflex`
took about 38 ns in B and 30 ns in A across the three dtypes. Counting
infinities in 16,384 Float64s took about 15 µs in B, a 50× improvement.
Int64 and Bool can never be infinite. The same count on those arrays
returns zero in about 27 ns without scanning their elements. Such results
depend heavily on the dtype and shape.

Build against each revision's source tree, using the same driver.
Save each invocation's stdout separately, then prepend the revision and
pair number to each data row.

```sh
pixi run mojo build --fp-mode contract=off -I src tests/perf/phrase-optimizer/classifier_bodies.mojo -o build/classifiers
build/classifiers
build/classifiers --fold
```

### Scalar self-comparison

A [follow-up](classifier_atoms.csv.gz) keeps the written comparison for
scalar `unequal reflex` and the classifier for arrays. Run the same driver
without `--fold` and keep the `isnan` rows. Compare `base` (the evaluator at
`35b6d24`) with `atom` (this change) in order AB, BA, BA, AB.

The median optimized base / atom ratio across 24 paired blocks was
1.12× on scalar Int64, 1.23× on Bool and 1.17× on Float64. Array ratios
ranged from 1.00× to 1.11× despite using the same array algorithm. This
small experiment on a shared machine supports the scalar choice but
leaves the magnitude uncertain.

### Reading and counting sign bits

The written test copies each Float64 sign onto one and compares that
number with zero. The optimized test reads the sign bit directly. Under
`numpy.sum`, it counts those bits without storing the Boolean array.
The direct control calls `numpy_signbit` and, for the count, passes its
materialized result to `numpy_sum`.

| Float64 input | Written / optimized sign test | Direct / optimized sign test | Written / optimized count | Direct / optimized count |
| --- | ---: | ---: | ---: | ---: |
| Scalar | 1.75× | 0.92× | 2.85× | 1.75× |
| 16 | 6.72× | 0.99× | 34.16× | 5.58× |
| 16,384 | 99.60× | 1.00× | 44.92× | 1.44× |
| 32 × 32 | 66.27× | 0.99× | 44.69× | 1.67× |

These [576 batches](classifier_signbit.csv.gz) use the evaluator at
`cdd43dd` on a shared Apple M4 with contraction off. Build the driver
as above. Run `build/classifiers --signbit` and
`build/classifiers --signbit --fold` in four pairs, reversing the order
in pairs two and three. Prepend the pair number as `run`. Each process
checks all 16 mutations before timing and cycles through them in each
batch. All batches reached 2 ms.

Each entry is the median of 24 within-block time ratios across the four
runs and six permutations of method order. The optimized count beat the
materialized count in all 96 blocks. The direct scalar sign test took
about 25 ns versus 27 ns optimized. These timings include input mutation
and result consumption and exclude compilation. Small differences can
vary with machine load.

### Equality from ordered comparisons

The written phrase checks both directions of order and excludes unordered
arguments. The optimized expression checks storage and calls the same
`Equal.dyad` as the direct control. The three paths agreed on result bits
and storage for every input checked by the [driver](equal_bodies.mojo).

| Left and right shapes | Type pairs | Written / optimized | Direct / optimized |
| --- | ---: | ---: | ---: |
| Two scalars | 9 | 16.46–17.67× | 0.82–0.87× |
| Two 32-element vectors | 9 | 25.02–25.89× | 1.21–1.25× |
| 4 and 4 × 2 × 3 | 9 | 17.39–17.82× | 1.04–1.05× |
| 4 × 2 × 3 and 4 | 9 | 17.07–17.67× | 1.02–1.03× |
| Scalar and 8 × 8 | 3 | 20.05–20.75× | 1.06–1.08× |
| 8 × 8 and scalar | 3 | 20.52–20.98× | 1.09–1.10× |
| Two 32 × 32 matrices | 3 | 31.85–33.22× | 1.35–1.42× |
| Two 64 × 256 matrices | 3 | 32.62–34.77× | 1.36–1.44× |

Each range spans the medians for the tested type pairs. Nine pairs cover
all ordered combinations of Bool, Int64 and Float64. Three pairs use
matching types. Each median uses 24 within-block ratios from four runs
and six method orders. The optimized expression took less time than the
written tree in all 1,152 blocks. Direct scalar calls were faster still.
For two Float64 scalars the medians were 1,260 ns written, 76 ns optimized
and 64 ns direct. The array timings also varied between the two callers
of the same kernel. These measurements do not explain why.

The [3,456 batches](equal_bodies.csv.gz) used the evaluator at `4716ce2`
on a shared Apple M4 with Mojo 1.1.0 and contraction off. Build once
and run the binary four times, saving each CSV with a leading `run`
column numbered 1 through 4.

```sh
mkdir -p build
pixi run mojo build --fp-mode contract=off -I src \
  tests/perf/phrase-optimizer/equal_bodies.mojo -o build/equality
build/equality --check
build/equality
```

Each process checks 32 paired mutations per case before timing, including
values around the Float64 tolerance boundary, integer precision limits,
infinities and NaNs. Empty shapes and mismatched frames get separate
untimed checks. Timed batches repeat whole mutation cycles, change the
first atom of each argument and consume three output positions. All
batches reached 2 ms and reproduced the expected observation totals.
Compilation, preflight and CSV output are excluded.

### Magnitude from sign and multiplication

The Float64 phrase copies the sign of positive one. The Int64 phrase
looks up a multiplier of 1 or −1 from the sign comparison and multiplies
with wrapping arithmetic. Both [expressions](magnitude_bodies.mojo)
compiled to the magnitude shortcut. The table shows median nanoseconds
per call and the median of the written / optimized ratios in each block.

| Type | Shape | Written | Optimized | Direct | Ratio |
| --- | --- | ---: | ---: | ---: | ---: |
| Int64 | Scalar | 433 | 21.5 | 20.5 | 19.99× |
| Int64 | 32 | 2,809 | 99.6 | 97.5 | 28.20× |
| Int64 | 32 × 32 | 45,408 | 1,023 | 1,016 | 44.56× |
| Int64 | 65,536 | 2,726,765 | 60,316 | 60,346 | 45.18× |
| Float64 | Scalar | 25 | 22 | 20.5 | 1.14× |
| Float64 | 32 | 287 | 86.7 | 83.1 | 3.31× |
| Float64 | 32 × 32 | 1,944 | 570 | 558 | 3.42× |
| Float64 | 65,536 | 100,831 | 18,531 | 18,553 | 5.43× |

The optimized phrase beat written evaluation in all 192 blocks. Direct
scalar calls were a little faster still. The [576 batches](magnitude_bodies.csv.gz)
used `ea15b7d` on a shared Apple M4 with Mojo 1.1.0. Each row above covers
four processes and all six method orders per process. Small differences
can vary with load.

```sh
mkdir -p build
pixi run mojo build --fp-mode contract=off -I src \
  tests/perf/phrase-optimizer/magnitude_bodies.mojo -o build/magnitude
build/magnitude --check
build/magnitude
```

Run the binary four times and prepend a run number to each CSV record.
Before timing, the driver checks input preservation, output storage and
every result bit, including the smallest Int64, signed zeros, subnormals,
infinities and NaN payloads. Each timed batch changes the first atom,
observes three positions per call and repeats full cycles of 17 states.
All batches reached 2 ms and matched their expected checksums. Compilation,
preflight and CSV output are excluded.

## Pairwise minimum

The [written expression](../../trials/primitive-basis/pair-min.mojj)
broadcasts the inputs and takes the minimum of each two-element list.
The compiler can use a direct call to `numpy.minimum` when both inputs
are Float64 and the right input contains no signaling NaN.

On a shared Apple M4 with Mojo 1.1.0 and the library at `b5b7767`, the
shortcut beat written evaluation in all 132 paired measurements without
a signaling NaN. Across two runs of 11 workloads, the median ratio of
written to optimized time ranged from 5.72× to 85.50×. The table shows
selected results from the first run, in median nanoseconds per call.
Ratios use the median of the six within-block ratios.

| Inputs | Written | Optimized | Direct | Written / optimized |
| --- | ---: | ---: | ---: | ---: |
| Two scalars | 511 | 68 | 60 | 7.54× |
| Two 32 × 32 arrays | 511,063 | 6,609 | 6,530 | 76.69× |
| 4 × 1 and 1 × 8 | 23,121 | 908 | 1,168 | 21.13× |
| 2 × 0 × 3 and 3 | 4,114 | 762 | 668 | 5.72× |
| Two scalars, signaling NaN on right | 541 | 618 | 69 | 0.87× |

A signaling NaN on the right keeps the written evaluation because
the direct call can raise invalid when the pair reduction would stop
at a NaN on the left. The five fallback workloads showed no consistent
gain, with ratios from 0.87× to 1.08× across both runs. The separate
[flag test](../../trials/primitive-basis/predicate-status/minimum.mojo)
checks this distinction. The timings alone cannot establish it.

```sh
mkdir -p build
pixi run mojo build --fp-mode contract=off -I src \
  tests/perf/phrase-optimizer/minimum_pairs.mojo -o build/minimum_pairs
build/minimum_pairs --check
build/minimum_pairs
```

The [driver](minimum_pairs.mojo) checks shapes, types, input preservation
and result bits for 16 states per workload before timing. Each block
times all three paths, with all six orders represented. Calls include
changing inputs and observing the result. All batches lasted at least
1 ms and matched their expected checksums. The [samples](minimum_pairs.csv)
combine two invocations of the same binary with a run number prepended.

## Log sigmoid and adjacent differences

How much does recognizing the entire phrase buy when its parts can
already run optimized code? The [driver](shortcuts.mojo) calls the
written root directly with `_generic_monad` and compares that with
normal dispatch through `monad`. Both paths can optimize child verbs.

On a shared Apple M4 with Mojo 1.1.0 and the library at `dad04c0`,
all three log sigmoid inputs without NaNs cleared the 1.10× target
under both timing methods. Of 24 eligible difference cases, 23 cleared
it in repeated batches and 21 in alternating calls. All misses were
Float64 vectors using ordinary `minus`. The vector optimizer can
already evaluate the inner fork on these inputs.

| Phrase and input | Bypass (ns) | Enabled (ns) | Repeated | Alternating |
| --- | ---: | ---: | ---: | ---: |
| Log sigmoid, scalar | 80 | 45 | 1.83× | 1.40× |
| Log sigmoid, 1,024 floats | 45,326 | 9,033 | 5.02× | 4.88× |
| `minus`, 1,024 floats | 2,206 | 2,202 | 1.00× | 1.02× |
| `minus`, 4 × 128 floats | 30,773 | 3,086 | 10.21× | 10.16× |
| `numpy.subtract`, 4 × 128 integers | 33,991 | 2,277 | 14.48× | 13.04× |
| `unequal`, 4 × 128 Booleans | 59,566 | 2,840 | 20.27× | 22.85× |

The time columns give median nanoseconds per call in repeated batches.
Each ratio is the median of six paired bypass / enabled ratios. The
fallbacks showed no consistent improvement. With a final NaN, log sigmoid
ratios ranged from 0.97× to 0.99×. Empty differences and checked integer
subtraction ranged from 0.93× to 1.02×.

```sh
mkdir -p build
pixi run mojo build --fp-mode contract=off -I src \
  tests/perf/phrase-optimizer/shortcuts.mojo -o build/shortcuts
for suite in log diff; do
  build/shortcuts --"$suite" --check
  build/shortcuts --"$suite" >"build/$suite.csv"
done
```

The [samples](shortcuts.csv) combine those two files with one header.
Before timing, each workload checks shape, dtype, input preservation and
output bits at four steps of the input cycle. Each block uses the same
calibrated call count for both paths. Repeated batches switch which path
goes first between blocks. Alternating calls switch order within a block
and include more clock reads. Both methods vary the input where possible
and check a weighted sum of the first, middle and last result atoms.
All 480 pairs met the 1 ms target per path. These measurements exclude
compilation and do not test floating-point exception flags.

## Two folds for signed minimum

The [written phrase](../../trials/primitive-basis/signed-minimum.mojj)
takes the minimum twice, once on the values and once on their signs.
On a nonempty Float64 array without NaNs, one native minimum can do
both jobs. The timed path includes checking the array for NaNs.

With the same driver and procedure as above, run
`build/shortcuts --min --check` followed by `build/shortcuts --min`. These [samples](signed_minimum.csv)
use `738d81ff` on a shared Apple M4 with contraction off. Each ratio is
the median of six paired times with the root shortcut bypassed divided
by time with it enabled. All 96 pairs met the 1 ms target per path.

| Input | Repeated | Alternating |
| --- | ---: | ---: |
| Scalar | 18.04× | 12.19× |
| One value in a vector | 16.38× | 10.86× |
| 8 values | 29.55× | 22.35× |
| 1,024 values | 55.00× | 54.65× |
| 65,536 values | 57.05× | 56.42× |
| 4 rows of 128 | 53.58× | 52.93× |
| 8 values ending in NaN | 1.00× | 1.00× |
| 1,024 values ending in NaN | 1.03× | 1.00× |

For 65,536 values the median repeated call took 4.67 ms with the root
bypassed and 84.6 µs with it enabled. The last two rows exercise fallback.
The scan reads the entire vector before finding a NaN, then both paths
evaluate the written folds. There is no clear speedup in those rows.

## Ruling out impossible recipes

A run of `behead` calls shares its first word with three difference
recipes. All require an outer `rank`. The compiler now checks this
before parsing a candidate during lowering. The same filter applies
when searching across two compositions.

Using the [lowering driver](recipe_lowering.mojo) with `cebf8dd` (old)
and `3669aaa` (new) on a shared Apple M4, the two new cases spent much
less time in lowering. The other results varied. In particular,
`no_candidate` was slower in all four pairs. That control contains just
one call, so it reaches neither lookup site. The timings do not explain
the difference.

| Case | Median old / new | Range across four pairs |
| --- | ---: | ---: |
| 16 calls to `behead` | 6.41× | 6.00–7.37× |
| 65,536 shared `behead` stages | 8.26× | 7.76–8.63× |
| One call to `numpy.tanh` | 0.84× | 0.75–0.88× |
| 16 calls to `numpy.tanh` | 1.00× | 0.95–1.09× |
| 65,536 shared `numpy.tanh` stages | 1.00× | 0.91–1.35× |
| Single match | 1.01× | 0.86–1.23× |
| Many different matches | 0.99× | 0.84–1.19× |

The [samples](recipe_roots.csv) cover all 14 cases using the
[paired procedure](#recipe-lookup-during-lowering) above. Use the driver
beside these samples for both builds. All 896 blocks agreed on source
and output sizes, source depth, stage count and structural digest within
each case. The timer excludes the compile-time work of deriving the
lookup keys.

## Whole-array statistics and row integrals

Run `build/shortcuts --reductions --check` and then
`build/shortcuts --reductions` using the [driver and build instructions](#log-sigmoid-and-adjacent-differences).
Each case compares the written phrase with and without its root
shortcut. Child optimizations stay on in both paths. These
[baseline samples](whole_reductions.csv) use the library at
`a403eef8` on a shared Apple M4 with contraction off. All 348 pairs
met the 1 ms target per path. Each ratio is the median of six paired
times, bypassed divided by enabled.

| Phrase and input | Repeated | Alternating |
| --- | ---: | ---: |
| Mean, 8 values | 5.93× | 4.92× |
| Mean, 65,536 values | 0.86× | 0.89× |
| Mean, 1,024 values ending in NaN | 0.78× | 0.78× |
| Population variance, 65,536 values | 13.45× | 13.52× |
| Population variance, 512 rows of 128 | 14.42× | 13.55× |
| Trapezoid, 65,536 values | 0.98× | 1.00× |
| Trapezoid, 512 rows of 128 | 31.71× | 31.27× |

For 65,536 values the median repeated variance call fell from 1.62 ms
to 123 µs. A mean of the same vector took 60 µs with the root
bypassed and 71 µs with it enabled. The shortcut checks the input for
nonfinite values before computing a mean. A NaN in the last position
costs a full scan followed by the written phrase. Empty inputs also
fall back. For a vector, the inner trapezoid phrase already has a
shortcut. Recognizing the outer rank saves much more on a matrix,
where the written phrase visits each row separately.

### Skipping the mean's input scan

The mean now uses the same tree of additions and the same positive
count even when an array contains infinities or NaNs. This removes
the preliminary scan. Variance still checks its inputs. In the
[second run](whole_reductions_no_mean_scan.csv) of the same procedure,
all 348 pairs again met the target. Here are the mean results.

| Input | Repeated | Alternating |
| --- | ---: | ---: |
| Empty vector | 1.00× | 1.02× |
| 8 values | 5.61× | 4.68× |
| 1,024 values | 1.35× | 1.35× |
| 65,536 values | 1.21× | 1.21× |
| 512 rows of 128 | 1.22× | 1.22× |
| 1,024 values ending in NaN | 1.34× | 1.35× |

For the long vector, the median repeated call took 60.8 µs with the
root bypassed and 50.2 µs with it enabled. Each row compares two paths
in one binary. The two builds ran at different times on a shared machine.

## Checked addition from subtraction

Build the [driver](#log-sigmoid-and-adjacent-differences), then run
`build/shortcuts --add --check` and `build/shortcuts --add`. Each pair
compares `Implementation.dyad` with `dyad` in the same binary. Both
paths can optimize child verbs. The left input stays fixed while the
first atom on the right cycles through four values on nonempty inputs.
The left input starts as a copy of the right, except in the scalar
extension cases, which use 17 or 2.5 on the left.

All [204 pairs](checked_addition.csv) met the timing duration target on
a shared Apple M4 with Mojo 1.1.0, contraction off and the library at
`d3914028`. Each ratio is the median of six paired times with the root
bypassed divided by the time with it enabled.

| Input | Repeated | Alternating |
| --- | ---: | ---: |
| Int64 scalar | 2.66× | 2.26× |
| Float64 scalar | 1.75× | 1.59× |
| Empty Float64 vector | 1.85× | 1.66× |
| 65,536 integers | 2.99× | 2.99× |
| 65,536 floats | 7.95× | 7.95× |
| Scalar plus 1,024 floats | 10.24× | 9.92× |
| 1,024 floats ending in NaN | 0.98× | 0.99× |

The integer shortcut replaces three checked subtractions with one
checked addition. For the long Float64 vector, the dense addition
kernel took 179 µs per repeated call against 1,424 µs for the written
subtraction of a negation. Empty vectors skip broadcast setup. A NaN
at the end of the right input costs a full scan before fallback.

## Transpose by folding axis widths

Build the [driver](#log-sigmoid-and-adjacent-differences), then run
`build/shortcuts --transpose --check` and `build/shortcuts --transpose`.
The [phrase](../../trials/primitive-basis/transpose-fold.mojj) builds
a grid of source addresses and gathers the atoms. Enabling the root
shortcut lets native transpose move them directly. Both paths keep
child optimizations. Preflight checks the reversed dimensions, dtype,
atom bits and unchanged input across four input states.

All [480 timing pairs](transpose_fold.csv) met the duration target on a
shared Apple M4 with Mojo 1.1.0, contraction off and the library at
`915b8f1f`. Each entry is the median of six paired ratios of time
with the root bypassed to time with it enabled.

| Input | Repeated | Alternating |
| --- | ---: | ---: |
| Float64 vector of length 1,024 | 1.00× | 1.00× |
| Float64 matrix of shape 0 × 3 | 0.99× | 1.00× |
| Float64 matrix of shape 2 × 3 | 12.32× | 11.28× |
| Float64 matrix of shape 2 × 3 ending in NaN | 12.83× | 11.10× |
| Float64 array of shape 2 × 1 × 3 × 5 | 26.58× | 24.68× |
| Int64 matrix of shape 128 × 512 | 61.61× | 65.68× |
| Float64 matrix of shape 128 × 512 | 73.16× | 72.35× |
| Bool matrix of shape 128 × 512 | 93.51× | 92.13× |

For the largest Float64 matrix the repeated median fell from 6.90 ms
to 94 µs per call. Vectors and empty arrays keep the written path in
both runs. The ratios measure the cost of spelling out the fold versus
recognizing it. A call already written as `transpose` uses the native
implementation by default.

## Signed iota from growing digits

Run `build/shortcuts --iota --check` for preflight and
`build/shortcuts --iota` for timings. The
[written fold](../../trials/primitive-basis/iota-digits.mojj) grows one
list of digits per axis and adds shifted rows to the trailing grid.
The shortcut computes the offsets directly. Both paths keep child
optimizations. Where possible, each call flips the sign of the first
nonzero extent without changing the dimensions. Preflight checks
dimensions, Int64 storage, every atom and the unchanged control.

All [192 timing pairs](iota_digits.csv) met the duration target on a
shared Apple M4 with Mojo 1.1.0, contraction off and the library at
`722b8098`. Each entry is the median of six paired ratios of time
with the root bypassed to time with it enabled.

| Int64 control | Repeated | Alternating |
| --- | ---: | ---: |
| Empty list, one scalar result | 4.80× | 4.26× |
| Scalar of magnitude 1 | 9.80× | 8.40× |
| Scalar of magnitude 8 | 31.45× | 26.87× |
| List with magnitudes 2, 3 | 18.67× | 17.46× |
| List with magnitudes 2, 3, 4 | 24.21× | 22.87× |
| List with magnitudes 2, 0, 3 | 0.99× | 0.98× |
| List with magnitude 257 | 882.07× | 810.71× |
| List with magnitudes 64, 65 | 33.22× | 32.33× |

Repeated append copies every partial digit list. For width 257 the
repeated median fell from 1.41 ms to 1.60 µs. Even in reference mode,
the name `iota` already skips the fold for widths above 256 or grids
above 4,096 atoms. These ratios apply to the spelled-out expression.
With a zero width the guard keeps that expression and adds a small
cost in this run.
