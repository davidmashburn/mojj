# Dense linear algebra experiments on Apple M4

These experiments test the [scientific roadmap at 08fff0b](https://github.com/davidmashburn/mojj/blob/08fff0ba85f4c3ae50b2bec025f15ad0edb6a404/plans/numpy-scipy.md#open-questions-for-dense-linear-algebra). They ran on macOS 27.2.1 with Mojo 1.1.0 and Apple Accelerate. Timed runs were serialized. Each report includes source, reproduction commands, correctness checks, timing boundaries and raw results.

| Experiment | M4 observation | Implementation decision supported |
| --- | --- | --- |
| [Diagonal of a product](diagonal/README.md) | At 256 square the full Accelerate product plus extraction still led. At 512 and 1024 the guarded diagonal-only prototype took 0.350 and 1.498 ms, against 0.632 and 5.427 ms for Accelerate. Returning to generic evaluation when an output is NaN preserved payload bits on the exceptional fixtures. | Pursue the expression rewrite with semantic guards. Shape, numerical contract and output use matter when selecting a path. |
| [Full products and small batches](gemm/RESULTS.md) | For batches of 256 matrices, the allocating fixed-shape Mojo wrapper beat one DGEMM call per matrix by 8.27× at 3×3 and 1.87× at 8×8. For a single 1024-square product, Accelerate beat the allocating blocked Mojo prototype by 44.2×. | Specialize the small contiguous shapes. Keep tuned GEMM as the performance reference for general matrix products. |
| [Pivoted solve](solve/REPORT.md) | At 4×4 with one right-hand side the Mojo solver won. At 256×256 Accelerate was about 34× faster. Both missed the Hilbert-12 forward-error budget. Only the native solver passed the well-conditioned subnormal fixture. | Keep per-regime accuracy gates and high-precision references alongside speed comparisons. The evidence supports a small-system prototype. |

The diagonal control uses the original Mojj matrix product followed by extraction. The three trials above used experimental wrappers.

## Packaged M4 dispatch

The integrated Float64 operations include allocation, validation and provider lookup in their timings. The automatic matrix product attempts Accelerate when `m × k × n ≥ 64,000`. The solve attempts it for eligible finite square systems at `n ≥ 48`. Either operation can fall back to native Mojo when the provider is unavailable. The Linux/OpenBLAS timing comparison still needs native x86-64 hardware.

- [Packaged matrix product measurements](dispatch-matmul/README.md)
- [Packaged solve measurements and numerical checks](dispatch-solve/README.md)

The integrated changes passed `pixi run test`, `pixi run demo`, `pixi run package-smoke`, and `pixi run test-docs` on the M4 with Mojo 1.1.0. A precompiled Linux x86-64 package also passed `test_dense`, `test_diagonal_dense`, `test_matmul_backend`, and `test_solve_backend` under QEMU with `--fp-mode contract=off`. The VM run exercised native Mojo fallback without Accelerate.
