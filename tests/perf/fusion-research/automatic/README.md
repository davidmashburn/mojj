# Automatic fusion through Expr.monad

The holdout uses three operations, with left and right scalar binding and an explicit negative axis. The compiler derives the three stages from this phrase, in execution order.

```text
(numpy_add bind 0.125) of ((numpy_diff axis _1) of (2.5 bind numpy_add))
```

The same test program was compiled against the source at b4eac7b and against the local vector-region change. Each executable runs the public phrase and the individual native arithmetic operations on identical inputs. It compares dtype, shape and Float64 bits on seven vector lengths, exceptional values and a matrix. A separate check on the candidate confirmed that the vector guard selected all three stages and the matrix missed the guard.

| Vector length | Baseline Expr (µs) | Fused Expr (µs) | Separate operations in candidate build (µs) |
| ---: | ---: | ---: | ---: |
| 32 | 0.638 | 0.069 | 0.600 |
| 1,024 | 4.661 | 0.962 | 4.593 |
| 8,192 | 33.444 | 7.472 | 33.472 |

Medians over seven alternating blocks per shape on Apple M4, with Mojo 1.1.0 and floating-point contraction disabled. Every timed pair produced the same sink. Each call varies the input and returns a newly owned output. Compilation and preparation are outside the measurements. The experiment tests this phrase and host. It supplies no comparative evidence about deeper chains of differences or other CPUs. [Original samples](baseline.csv) · [Candidate samples](automatic.csv)

Build the driver against either checkout by changing the include path. Run without the extra argument for correctness only.

```sh
pixi run mojo build --fp-mode contract=off -I src tests/perf/fusion-research/automatic/holdout.mojo -o build/automatic-holdout
build/automatic-holdout measure
```
