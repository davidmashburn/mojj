# Pivoted Float64 solve experiment

The native Mojo prototype passes the ordinary, forced-pivot, row-scaled,
multiple-RHS, and subnormal-pivot fixtures. Both implementations fail the fixed
forward-error budget for Hilbert-12 despite small residuals. The installed
Accelerate new LAPACK implementation additionally returns `INFO=0` with nonfinite
answers on a well-conditioned system scaled into the subnormal range. These are
observations about this prototype and this installed library, not a production
solver validation.

## Reproduction and environment

From the repository root:

```sh
python3 tests/perf/dense/solve/run.py
# Run with exclusive machine time for comparable timings:
python3 tests/perf/dense/solve/run.py --timing
```

The script uses only standard-library Python, the pinned pixi Mojo toolchain,
Apple clang, and Accelerate. The captured environment is an Apple M4, macOS
27.2.1 arm64, Mojo 1.1.0 (`8189361e`), and Apple clang 21.0.0. The benchmark uses
`ACCELERATE_NEW_LAPACK` with LP64 integers; the linked symbol is
`_dgesv$NEWLAPACK`. Mojo compiles at its default `-O3` with
`--fp-mode contract=off`. Thread environment variables request one thread, but
actual Accelerate thread use was not independently observed.

[Metadata](results/metadata.json) records the repository revision, dirty state,
source hashes, executable hashes, and capture time. [Build output](results/build.log)
records the actual commands and compiler warnings. Binaries and generated binary
fixtures live outside the checkout; the deterministic fixture generator and
per-fixture input hashes make them reproducible.

## Accuracy method and fixed budgets

Both backends receive the same Float64, column-major A and B. Right-hand sides
are rounded once from high-precision A times a known solution. The independent
reference solves the **exact serialized Float64 system** with 160-digit Decimal
arithmetic; it does not assume that the original known solution survived B's
rounding. For every nonsingular fixture of size at most 16, a 240-digit solve
checks reference convergence. Their maximum absolute disagreement is below
`4e-146`. Condition numbers for these small systems are independently computed
as `||A||inf * ||inverse(A)||inf` using the Decimal reference.

Errors are computed in Decimal for every RHS, then the maximum is reported:

* Scaled residual: `||A*x-b||inf / (||A||inf*||x||inf + ||b||inf)`.
* Forward error: `||x-x_reference||inf / ||x_reference||inf`.

Budgets are declared per fixture in `run.py` before outputs are inspected.
The ordinary, pivoted, and multiple-RHS cases require residual at most `5e-14`
and forward error at most `1e-10`. The row-scaled case keeps that residual budget
and permits `1e-9` forward error. Hilbert-8 permits `1e-6` and Hilbert-12 `1e-4`
forward error. The subnormal case permits `1e-11` residual and `1e-10` forward
error. Singular fixtures must return positive `INFO`; no solution is assessed.
No budget was relaxed after seeing results.

[Full correctness observations](results/correctness.json) include dimensions,
budgets, reference swaps, condition numbers, and every backend's outcome. The
adjacent `*-native.txt` and `*-accelerate.txt` files retain returned `INFO` and
every solution element as its exact Float64 bit pattern.

| Fixture | Native residual / forward error | Accelerate residual / forward error | Outcome |
|---|---:|---:|---|
| Dense nonsymmetric, n=4..256, one RHS (worst) | 1.20e-15 / 2.66e-15 | 9.03e-16 / 2.00e-15 | Both pass |
| Multiple RHS, 16x8, 64x8, 128x16 (worst) | 1.30e-15 / 2.89e-15 | 1.30e-15 / 2.89e-15 | Both pass |
| Reversed rows, n=16, four RHS, 8 swaps | 2.02e-16 / 4.44e-16 | 1.02e-16 / 2.22e-16 | Both pass |
| Row scales 2^-400 through 2^400, n=8 | 2.46e-17 / 3.11e-13 | 4.07e-17 / 3.82e-13 | Both pass |
| Hilbert-8, two RHS | 1.57e-17 / 5.07e-8 | 1.34e-17 / 8.43e-8 | Both pass |
| Hilbert-12, two RHS | 5.02e-17 / 0.0693 | 2.88e-17 / 0.0769 | Both fail forward budget |
| Uniform 2^-1030 scale, n=2, two RHS | Below 1e-150 / below 1e-150 | Nonfinite answer, INFO=0 | Native passes; Accelerate fails |
| Consistent and inconsistent singular 3x3 | INFO=3 | INFO=3 | Both report singularity |

The native implementation divides directly by each pivot and diagonal. It does
not form their potentially overflowing reciprocals. It uses partial row
pivoting and contiguous column-major trailing updates; it has no blocking,
explicit SIMD, iterative refinement, equilibration, or condition estimation.

## Subnormal scaling control

The self-contained [C control](subnormal_control.c) bypasses Mojo and its FFI
bridge. Every control solves `A = s * [[1, .5], [.5, 1]]`, `b = s * [1, .5]`,
whose exact solution is `(1, 0)` and infinity-norm condition number is 3.
Compile and run it independently:

```sh
clang -O3 tests/perf/dense/solve/subnormal_control.c -framework Accelerate -o /tmp/solve-subnormal-control
/tmp/solve-subnormal-control
```

The [captured sweep](results/subnormal-control.csv) returns `(1, 0)` for scales
`2^0`, `2^-900`, `2^-1022`, and `2^-1023`. At `2^-1030` and `2^-1050`, it returns
`INFO=0` and NaNs. The multi-RHS Mojo call similarly returns infinities. This
confirms that the observed failure survives removal of the Mojo bridge and is
caused by the absolute scale, rather than an ill-conditioned system. The library's
internal cause was not established.

## Timing scope

Only nonsingular fixtures for which **both** backends pass all accuracy budgets
are timed: 11 fixtures. Every call copies A and B into preallocated workspace
and performs factorization and solution; copying is inside the timer, allocation
and initial fixture loading are outside it. Neither backend pays a packing cost
because both receive column-major input. Native row swaps and Accelerate's
factorization/pivot handling are inside the timer.

Each timed invocation performs four warmups, then a calibrated batch targeting
20 ms. Nine paired blocks randomize backend order with a fixed seed. Every solve
is consumed. Each process's untimed preflight solution is rechecked before its
timings are retained; the final measured solution is not separately exported.
An [independent aggregate check](results/timing-sink-check.json) reconstructs the
Float64 accumulation from each preflight solution and repetition count; all 198
recorded batch sinks match within `1e-12` relative/absolute tolerance.
Reported ratios use matched blocks; process initialization is outside its timer.
Timings exclude both singular fixtures, Hilbert-12, and the subnormal failure.

| Fixture | Native median µs | Accelerate median µs | Native / Accelerate, paired median [min, max] |
|---|---:|---:|---:|
| n=4, RHS=1 | 0.091 | 0.314 | 0.291 [0.277, 0.300] |
| n=16, RHS=1 | 2.906 | 1.712 | 1.658 [1.632, 1.701] |
| n=64, RHS=1 | 142.730 | 22.067 | 6.465 [6.365, 7.120] |
| n=128, RHS=1 | 1091.158 | 69.757 | 15.643 [15.488, 16.247] |
| n=256, RHS=1 | 8541.000 | 252.949 | 34.129 [32.162, 37.803] |
| n=16, RHS=8 | 5.582 | 1.960 | 2.870 [2.775, 3.126] |
| n=64, RHS=8 | 183.975 | 23.843 | 7.677 [7.607, 8.526] |
| n=128, RHS=16 | 1436.429 | 70.521 | 20.389 [20.077, 24.982] |
| Forced swaps, n=16, RHS=4 | 4.319 | 1.887 | 2.273 [2.242, 2.321] |
| Row-scaled n=8, RHS=3 | 0.742 | 0.787 | 0.956 [0.922, 0.994] |
| Hilbert n=8, RHS=2 | 0.643 | 0.753 | 0.858 [0.801, 0.873] |

A ratio above 1 favors Accelerate. For the ordinary one-RHS family the observed
crossover lies between the sampled sizes 4 and 16; its exact location is
unmeasured. The larger-size gains are much greater than the observed paired
variation. The 4.4% row-scaled result is a small, machine-specific difference.
[All 198 timing observations](results/timings.csv) and [summaries](results/summary.json)
are retained. The orchestrator reserved exclusive benchmark time for this run;
CPU affinity, thermal state, and system background activity were not controlled.

## Interpretation and limits

Confidence is high in the saved correctness outcomes and the reproduced
subnormal failure on this machine. Hilbert-12 shows why a small backward residual
and `INFO=0` do not establish forward accuracy. General solver exposure needs an
explicit conditioning/accuracy policy and treatment of extreme absolute scales;
selecting Accelerate alone does not settle those requirements.

The timing comparison covers a simple native prototype and this installed
Accelerate implementation. It does not establish the best attainable Mojo
algorithm, a portable crossover, factorization reuse performance, or performance
for other layouts and sizes. NaN/Inf inputs, overflow-scale inputs, zero-size
systems, complex arithmetic, mixed precision, and broad randomized stress tests
were not tested. Core library test/demo/package-smoke suites were skipped because
no core code changed. No production solver was integrated, and no commit or push
was performed.
