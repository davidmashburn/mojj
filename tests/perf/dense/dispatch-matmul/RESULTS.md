# Recorded packaged-product results

The final run used Apple M4, macOS 27.2.1, Mojo 1.1.0, `contract=off`, and requested single-thread BLAS execution. It checked 30 shapes, seven input variants, and all three methods before retaining 1,080 timing observations. Times below are medians of 12 samples per method; the last column is the median paired native/forced-provider ratio from [the raw summary](results/summary.csv).

| Shape M×K×N | Public automatic | Public native | Forced Accelerate | Paired provider speedup |
|---|---:|---:|---:|---:|
| 3×3×3 | 0.135 µs | 0.135 µs | 7.006 µs | 0.02× |
| 8×8×8 | 0.170 µs | 0.170 µs | 6.679 µs | 0.03× |
| 32×32×32 | 5.857 µs | 5.785 µs | 8.803 µs | 0.65× |
| 36×36×36 | 9.096 µs | 9.154 µs | 9.185 µs | 1.00× |
| 40×40×40 | 9.197 µs | 13.425 µs | 9.166 µs | 1.46× |
| 48×48×48 | 9.490 µs | 20.975 µs | 9.466 µs | 2.22× |
| 64×64×64 | 9.896 µs | 44.585 µs | 9.934 µs | 4.50× |
| 128×128×128 | 19.722 µs | 352.821 µs | 19.688 µs | 17.93× |
| 256×256×256 | 85.946 µs | 2,829.500 µs | 87.188 µs | 32.16× |
| 512×512×512 | 697.500 µs | 25,344.500 µs | 655.500 µs | 38.68× |
| 1024×1024×1024 | 6,590.000 µs | 227,203.500 µs | 6,092.000 µs | 37.12× |
| 128×32×64 | 9.922 µs | 44.951 µs | 9.958 µs | 4.54× |
| 32×128×64 | 9.979 µs | 43.536 µs | 9.969 µs | 4.36× |
| 1×64×1024 | 9.307 µs | 13.987 µs | 9.327 µs | 1.51× |
| 1024×64×1 | 10.316 µs | 79.232 µs | 10.248 µs | 7.71× |
| 2×32768×1 | 30.332 µs | 106.500 µs | 30.245 µs | 3.52× |

The automatic path stays native below 64,000 scalar multiply-accumulate positions. Four smaller thin cases also favor native and remain below the cutoff. The final 36-square result confirms the earlier crossover pass was too marginal to justify that size as the policy boundary. The automatic and forced-provider paths use the same DGEMM once dispatched; their observed differences at large sizes reflect separate samples and the different position in each measurement block, rather than an additional arithmetic optimization.

Confidence is high in the large-product ordering on this recorded warm workload and moderate in the exact crossover policy. This is one machine and one toolchain with a deterministic dyadic case family. Another processor, toolchain, BLAS thread policy, cold-allocation workload, or a shape with a different arithmetic/memory ratio could move the boundary. No performance claim is made for Linux, noncontiguous arrays, batches, or a general advantage of native Mojo GEMM.
