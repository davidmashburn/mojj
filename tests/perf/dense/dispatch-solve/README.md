# Packaged scientific solve dispatch

This measures the integrated `solve(A, b)` path from a temporary precompiled
`mojj.mojoc`, including shape and finite-input validation, allocation, row-major
packing, factorization, solution, result packing, and cleanup. The accelerated
path also includes opening Accelerate and resolving its LAPACK symbol on each
call. No extra linker flags or C bridge are used. Process startup, fixture
generation, preflight checks, and warmup are outside the timer.

Run from the repository root with exclusive machine time:

```sh
python3 tests/perf/dense/dispatch-solve/run.py
```

The harness rebuilds the package, compiles its benchmark against that package,
and runs `tests/test_solve_backend.mojo` against the same package before timing.
`native` and `accelerate` call the packaged internal backend-selection hook;
`auto` calls public `solve`. Both forced paths retain the same validation and
ownership costs. Unsafe finite ranges still select native division even when
Accelerate is forced. The script refuses to choose a crossover if the optional
DGESV provider is unavailable.

The deterministic dense matrices are nonsymmetric and strictly diagonally
dominant. One-RHS fixtures use vector nouns; eight-RHS fixtures use matrix
nouns. Each RHS is generated from the recorded formula for a known solution.
Every invocation checks maximum absolute disagreement from that generating
solution against `2e-12` and a scaled residual against `5e-14` before timing.
The generating solution is a useful accuracy check for these well-conditioned
fixtures, rather than an arbitrary-precision solve of the serialized system.
The measured checksum is independently reconstructed from the generating
solution with an absolute `2e-8` budget. The original
[solver experiment](../solve/REPORT.md) supplies separate Decimal-reference
accuracy and conditioning evidence.

Each invocation makes four warmup calls. A calibration batch selects a
repetition count targeting 15 ms. Seven blocks randomize the three backend
orders with seed 271828. Ratios are matched within blocks. Thread environment
variables request one thread; actual Accelerate thread use, thermal state,
CPU affinity, and system background activity are not independently controlled.

The solver uses a conservative dimension threshold of `n >= 48`, independent
of RHS count. The selection run and its source hashes are retained in
[selection.json](results/selection.json). The repeated final run verifies the
chosen automatic path against the final source.

The final capture used an Apple M4, macOS 27.2.1 arm64, and pinned Mojo 1.1.0
(`8189361e`) on 2026-11-30. Representative medians in microseconds are:

| n | RHS | Native | Accelerate | Auto | Paired native / Accelerate, median [min, max] |
|---:|---:|---:|---:|---:|---:|
| 32 | 1 | 21.699 | 25.790 | 21.642 | 0.844 [0.738, 1.027] |
| 48 | 1 | 67.310 | 32.291 | 32.242 | 2.083 [1.976, 2.274] |
| 128 | 1 | 1179.000 | 112.640 | 110.819 | 11.065 [5.891, 12.732] |
| 32 | 8 | 33.026 | 27.939 | 33.248 | 1.182 [0.918, 1.246] |
| 48 | 8 | 92.099 | 35.851 | 35.753 | 2.589 [2.532, 2.644] |
| 128 | 8 | 1372.182 | 105.855 | 106.283 | 12.853 [7.800, 16.061] |

At n=4 with one RHS, native takes 0.278 µs and forced Accelerate takes
14.140 µs. Including the scoped loader changes the usable crossover compared
with the earlier C-bridge experiment. Native remains selected below n=48.
At n=32 with eight RHS, Accelerate's modest gain varies across blocks.
At n=48 both RHS families favor Accelerate in every
saved final block. Confidence is high in those saved measurements and moderate
that n=48 is a useful policy for other well-conditioned systems on this host;
other shapes, host measurements, or a changed loader could change the policy.

Final results are recorded in [summary.json](results/summary.json), all paired
samples in [timings.csv](results/timings.csv), and raw invocation output in
[observations.jsonl](results/observations.jsonl). [Metadata](results/metadata.json)
records capture time, toolchain, host, source hashes, package/executable hashes,
and dirty checkout state. [Build output](results/build.log) records package
compilation and the focused packaged correctness suite.

All 432 final invocations pass the accuracy preflight and measured checksum
check: maximum absolute error from the generating solution is `3.11e-15`,
maximum scaled residual is `1.03e-15`, and maximum checksum disagreement is
`2.47e-13`. The packaged correctness log records the raw generated-subnormal
control returning `(True, 0)` with nonfinite output, followed by a passing solve
suite that recovers the expected finite answer.

The focused suite covers row pivoting, vector/matrix RHS layout, result
ownership, singular pivots, empty systems, malformed nouns, NaN/Inf rejection,
subnormal and huge finite input preflight, and nonfinite factor/solution
rejection. A fixture whose ordinary inputs create a subnormal LU pivot checks
the restart from native input copies after the installed provider returns NaNs.
Zero-column RHS matrices return empty without testing singularity.

The threshold is specific to this host, provider-loader implementation, and
fixture family. These timings do not establish portable speedups, a universal
crossover, conditioning guarantees, or the best achievable native algorithm.
Linux/non-macOS execution is not verified by this macOS run. The repository's
full test, demo, and package-smoke checks are separate from this focused harness.
