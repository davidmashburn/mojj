# Scientific unary fusion and difference reuse

The native Float64 vector evaluator fuses public scientific unary words with scalar-bound dyads and first differences. A straight composition applies each descriptor's scalar kernel in source order. When a later difference would repeat an expensive unary call, a forward traversal saves the previous input to each difference. Every valid output then uses the same subtractions as the eager array operations. A region handles up to two differences, so its entire rolling state fits in two Float64 slots. Deeper expressions can materialize an intermediate region. A standalone unary word uses its native array map.

## Timing

The trial compares the actual public expression, the corresponding separately evaluated native words, and two schedules on the same parsed expression. Pull computes an output from its source indices. Rolling advances each stage once for each valid input, keeping a previous sample at each difference. For expressions without differences the two schedule measurements call the same implementation and serve as a noise control.

Each block rotates and reverses the order of the four measurements. Each measurement warms its path, changes the first input each iteration, makes the output allocation observable and checksums the first result. The runner verifies that the four checksums in every block match. Outside the timed loops the trial compares dtype, shape, all finite and infinite element bits, NaN classification, and NumPy-style totals. The separate regression suite also compares NaN bits on selected inputs under default and contraction-disabled builds.

During discovery the public expression used pull. The three inputs used different starting offsets and eight paired blocks per length. The later holdout used three new offsets and longer blocks, with rolling enabled for the selected producers. The producer sweep uses positive finite timed inputs to cover the domains of logarithms and square roots. Its correctness cases also cover invalid domains. For two differences at lengths 257, 4,096 and 32,768, rolling beat pull in all nine seed-by-size medians for each of expm1, log1p, exp, log, cos, tanh and expit. Square root favored pull in eight of nine. With one difference, the seven selected producers favored rolling in seven to nine of nine. Sin and the absolute-value control appear in the separate main trial. The schedule selects measured producers by descriptor and only when a difference follows. [Producer samples](producers.csv.gz) · [Discovery samples](discovery.csv.gz)

The table shows median paired ratios for the integrated public expression over 24 blocks per size. Each cell gives time for separate words divided by public expression time, followed by pull time divided by rolling time where the schedules differ. Values above one favor the denominator. All 576 paired blocks had identical sinks. [Holdout samples](holdout.csv.gz)

| Public phrase in execution order | 31 atoms | 257 atoms | 4,096 atoms | 32,768 atoms |
| --- | ---: | ---: | ---: | ---: |
| sin, absolute, cos | 1.48 | 1.16 | 0.99 | 0.82 |
| multiply by 0.125, sin, subtract from 1.75 | 5.07 | 3.15 | 2.27 | 2.22 |
| sin, difference | 1.84 / 1.46 | 1.28 / 1.89 | 1.09 / 1.86 | 1.23 / 1.82 |
| sin, difference, add 0.25, difference | 2.95 / 2.17 | 1.93 / 2.95 | 1.60 / 3.31 | 1.95 / 2.35 |
| absolute, difference twice | 3.59 / 0.76 | 2.67 / 0.64 | 2.65 / 0.49 | 2.33 / 0.51 |
| multiply by 0.125, difference twice | 5.18 / 0.89 | 4.81 / 0.56 | 4.05 / 0.50 | 3.72 / 0.49 |

The straight sin–absolute–cos chain illustrates the limit of loop fusion for this workload. At 32,768 atoms, the separate array maps were faster in all three holdout seed medians. The experiment does not establish a break-even size for other chains or machines. Cheap differences favor pull, consistent with the square-root sweep. The final holdout and regression use an independently spelled native Float64 literal for 1.75 after a separate parser correction.

These measurements used an Apple M4, Mojo 1.1.0, and floating-point contraction disabled. Background VM and build activity varied during sampling. The ratios apply to these phrases, local build and inputs. No allocator instrumentation or second platform was used.

## Reproduction

From the repository root, build the driver and run it with no arguments for its main correctness checks. The Pixi regression task also exercises malformed shape and storage, invalid axes, argument types, matrices, operand direction, signed zeros, nonfinites, and independently rounded arithmetic under both compiler modes.

```sh
pixi run test-scientific-fusion
pixi run mojo build --fp-mode contract=off -I src tests/perf/fusion-research/scientific/trial.mojo -o /tmp/mojj-scientific
/tmp/mojj-scientific
python3 tests/perf/fusion-research/scientific/run.py /tmp/mojj-scientific /tmp/holdout.csv.gz 13 31 47
python3 tests/perf/fusion-research/scientific/run.py /tmp/mojj-scientific /tmp/producers.csv.gz 1 7 23 --sweep
```

## Paired NumPy and SciPy spellings

The two spellings of each of `log1p`, `cbrt` and `i0` share a scalar kernel.
At `d098f28` only `numpy.log1p` selected rolling reuse. The [baseline
run](paired-baseline.csv.gz) used seeds 23, 137 and 351. The [holdout
run](paired-rolling.csv.gz) used 17, 223 and 473 with reuse enabled for
all six spellings. Both runs used the M4 and Mojo build settings above.
Each run checked 1,152 blocks with four matching sinks per block.

Each range covers eight holdout medians, one for each spelling and length
combination, with 24 paired blocks per median. The lengths were 31, 257,
4,096 and 32,768. The last column counts wins for rolling against pull in
the least favorable group of 24.

| Kernel | Differences | Pull / rolling | Separate words / public phrase | Fewest wins |
| --- | ---: | ---: | ---: | ---: |
| log1p | 1 | 1.324–1.569 | 1.126–1.609 | 21 |
| log1p | 2 | 2.078–2.771 | 1.299–2.201 | 24 |
| cbrt | 1 | 1.120–1.541 | 1.233–1.513 | 22 |
| cbrt | 2 | 1.299–2.062 | 1.491–2.052 | 23 |
| i0 | 1 | 1.854–2.182 | 1.001–1.141 | 22 |
| i0 | 2 | 3.315–3.945 | 0.985–1.273 | 24 |

Both sets of medians favor rolling over pull throughout. For `i0`, public
evaluation can still cost slightly more than separate array operations.
These timings support reusing a producer before a difference. A producer
that runs only after the last difference gets no such benefit.

```sh
trial=tests/perf/fusion-research/scientific
pixi run mojo build --fp-mode contract=off -I src "$trial/paired.mojo" -o /tmp/mojj-paired
python3 "$trial/run.py" /tmp/mojj-paired /tmp/mojj-paired.csv.gz 17 223 473 --paired
```
