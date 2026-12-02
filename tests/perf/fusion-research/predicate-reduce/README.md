# Whole-array reductions of NumPy predicates

An ordinary monadic `Expr["numpy_any of numpy_isnan"]` can reduce directly over its input. The evaluator recognizes `numpy_any`, `numpy_all` and `numpy_count_nonzero` over `numpy_isfinite`, `numpy_isinf`, `numpy_isnan` and `numpy_signbit`. It returns the same typed scalar as the eager composition. Float64 classifications and signed integer tests feed the existing truth-reduction loop directly. Integer finiteness, integer NaN/infinity tests and all Bool classifications have constant results for a given length.

The evaluator checks the producer's input shape, dtype and storage before reading values or taking a shortcut. A valid input also fits its Bool intermediate. Empty input gives false for any, true for all and zero for count. Source data stays in its existing storage, including scalar nouns.

Only these four total classifiers are eligible. A fallible producer such as integer square must still check a late overflow even if an earlier atom decides the Boolean result. Signed-axis compositions can also fuse for contiguous lanes and dtype-constant classifiers. User verbs and other producer/consumer combinations retain their existing evaluation. [Signed-axis measurements](../predicate-axis/README.md)

## Checks

The public replay compares a compiled `Expr[consumer + " of " + producer]` with separate calls to `Expr[producer].monad` and `Expr[consumer].monad`. In both default and contraction-off builds, 6,336 exact scalar results and 96 malformed-input diagnostics matched. The Python oracle independently checks the masks with IEEE bit fields, then compares against pinned NumPy 2.5.5 across scalars, high-rank arrays and empty shapes.

The floating-point status fixture checks all four individual classifiers and all twelve materialized and composed phrases. In each compiler mode 8,232 observations preserved the native caller’s invalid flag. It tests both signs of signaling NaN, infinities, subnormals and zeros, followed by normal and empty inputs with the caller's invalid flag initially clear or raised. The native operations preserve that flag. The pinned Python ufuncs returned masks without newly raising invalid under both error modes. On this M4, nonempty Python ufunc calls cleared a preexisting flag and empty calls preserved it.

## Public expression timings

On Apple M4, 1,728 alternating pairs compared separately evaluated predicate and reducer expressions against their compiled `of` composition. The two arms consumed the same input. Two seeds and both compiler modes contributed eight paired blocks apiece per case. Every result was checked. The shortest batch lasted 69 µs on the 1 µs clock.

Each range spans the median paired eager/composed ratios for the corresponding cases, seeds and compiler modes.

| Case | 5 elements | 1,024 elements | 65,536 elements | 524,288 elements |
| --- | ---: | ---: | ---: | ---: |
| Any/all full scan | 13.00–22.11 | 1.25–1.78 | 1.31–2.00 | 1.40–1.71 |
| Count finite, all finite or one missing | 13.11–17.38 | 1.64–2.11 | 1.40–1.71 | 1.43–1.58 |

At 524,288 elements a first-decision Float64 phrase took 7.7–10.0 ns per compiled call, including loop overhead, compared with 0.22–0.35 ms for separate calls. The empty-vector ratios ranged from 12.9 to 20.6. The 30 allocation comparisons reproduced the initial study’s counts and bytes. The compiled compositions requested zero aligned runtime allocations in all 30 cases. [Paired measurements](expr-samples.csv.gz) and [allocation counts](expr-allocations.csv).

## Initial typed-kernel timings

On an Apple M4 with macOS 27.2.1 and Mojo 1.1.0, 1,728 paired samples compared public typed eager evaluation with the private candidate. Two seeds, two compiler modes and eight alternating blocks used the same owned vector. The loop changed an interior value without changing its classification and checked the result for every batch. Constant and first-decision arms used longer batches. Elapsed time was normalized per evaluation. The shortest batch lasted 71 µs on the 1 µs clock.

Each cell gives the range of median paired eager/fused ratios across applicable cases, seeds and compiler modes. Full scans include finite or last-exception scans for Float64 NaN/sign tests, and Int64 sign tests.

| Case | 5 elements | 1,024 elements | 65,536 elements | 524,288 elements |
| --- | ---: | ---: | ---: | ---: |
| Any/all full scan | 13.48–20.06 | 1.57–1.85 | 1.36–1.87 | 1.33–1.69 |
| Count finite, all finite or one missing | 13.41–20.18 | 1.63–1.99 | 1.43–1.70 | 1.47–1.68 |

Empty vector cases ranged from 12.69 to 17.96. For 524,288 elements, first-decision Float64 evaluations took 8.5–12.8 ns per fused call and 0.26–0.47 ms per eager call. Bool NaN and Int64 finite counts depend only on length. Their fused calls, including timing loop overhead, took 7.2–12.1 ns at that size. These measurements cover whole-array typed entry points, two data seeds and one machine.

Across the 30 tested operations and shapes the native runtime allocator counted zero requests from the candidate. For nine comparisons per shape, eager evaluation requested 8 bytes for an empty vector, 25 bytes for a 17-element vector and 65,584 bytes for shape (8, 32, 256). Both arms requested zero bytes for the three scalar Float64 comparisons.

The initial measurements predate phrase registration. The current drivers exercise public expressions. [Initial paired measurements](samples.csv.gz) and [initial allocation counts](allocations.csv).

## Reproduction

Run from the repository root. Set `NUMPY_PYTHON` to a Python executable with NumPy 2.5.5.

```bash
bench=tests/perf/fusion-research/predicate-reduce
work="$(mktemp -d)"
for mode in default strict; do
    flags=()
    if [ "$mode" = strict ]; then flags=(--fp-mode contract=off); fi
    pixi run mojo build "${flags[@]}" -I src "$bench/replay.mojo" -o "$work/replay-$mode"
    pixi run mojo build "${flags[@]}" -I src "$bench/timing.mojo" -o "$work/timing-$mode"
done
"$NUMPY_PYTHON" "$bench/oracle.py" "$work/replay-default" "$work/replay-strict"
python3 "$bench/samples.py" "$bench/expr-samples.csv.gz"
python3 "$bench/samples.py" "$work/samples.csv.gz" "$work/timing-default" "$work/timing-strict"
```

On macOS, use the shared aligned-allocation interposer and the standard C floating-point environment fixture.

```bash
runtime="$PWD/.pixi/envs/default/lib"
cc -O2 -dynamiclib "$bench/../prepared-borrow/count_mojo_allocs.c" \
    -L "$runtime" -lKGENCompilerRTShared -Wl,-rpath,"$runtime" -o "$work/count.dylib"
pixi run mojo build -I src -Xlinker "$work/count.dylib" "$bench/allocations.mojo" -o "$work/allocations"
DYLD_INSERT_LIBRARIES="$work/count.dylib" "$work/allocations"
cc -O2 -dynamiclib "$bench/fenv_probe.c" -o "$work/fenv.dylib"
for mode in default strict; do
    flags=()
    if [ "$mode" = strict ]; then flags=(--fp-mode contract=off); fi
    pixi run mojo build "${flags[@]}" -I src -Xlinker "$work/fenv.dylib" "$bench/fenv.mojo" -o "$work/fenv-$mode"
    "$work/fenv-$mode"
done
"$NUMPY_PYTHON" "$bench/fenv_oracle.py" "$work/fenv.dylib"
```
