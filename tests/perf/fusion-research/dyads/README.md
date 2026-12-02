# Scalar-bound NumPy dyads in vector compositions

The trial compares public `Expr.monad` with explicitly sequenced native NumPy words. The baseline build used the same checkout with the original add/difference vector matcher. The candidate extends that matcher to Float64 scalar-bound subtraction, multiplication, and division. Each output follows the original expression tree, including operand direction and rounding at each stage.

| Public expression in execution order | Length 32 | Length 1,024 | Length 8,192 |
| --- | ---: | ---: | ---: |
| Subtract from 2, multiply by −0.25, divide 3 by result | 8.00× | 3.30× | 3.02× |
| Subtract 0.125, difference twice, divide by 7 | 7.77× | 5.30× | 6.05× |
| Existing add, difference, add | 9.35× | 4.75× | 4.44× |
| Multiply by 0.5, difference three times | 3.38× | 2.77× | 2.05× |

Ratios divide median time for the separately evaluated words by median time for the candidate expression over seven alternating blocks. The last row exceeds the two-difference limit. Its outer difference executes separately and its eligible inner expression can still fuse. All timed pairs had identical sinks. The existing add/difference phrase remained faster than separate words in both builds. Concurrent compilation made absolute cross-build timings noisy. Measurements are local to an Apple M4 with Mojo 1.1.0 and floating-point contraction disabled. [Candidate samples](candidate.csv) · [Baseline samples](baseline.csv)

The driver checks empty and short vectors, lengths near a power of two, signed zeros, infinities, NaNs, subnormals, and a rank-two fallback. It compares shape, dtype, and all non-NaN bits. NaN results must agree in classification. The optimizer suite also checks individual NaN payload examples against native Mojo operations, operand order, separately rounded multiplication, malformed shapes, and integer dtype errors. These checks establish no canonical NaN encoding or cross-platform payload precedence.

Run the driver without an extra argument for correctness only.

```sh
pixi run mojo build --fp-mode contract=off -I src tests/perf/fusion-research/dyads/trial.mojo -o build/dyad-trial
build/dyad-trial measure
```
