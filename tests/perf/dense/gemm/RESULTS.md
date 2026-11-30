# GEMM result: bounded fixed-size kernels win; generic GEMM loses

On the recorded Apple M4, the ordinary-layout fixed 3x3 and 8x8 Mojo kernels beat the C loop of Accelerate `cblas_dgemm` calls at every tested batch size, in both prepared and allocating AoS scopes. All 288 paired fixed-kernel observations favor Mojo (the smallest paired ratio is 1.11x). This supports a narrow fixed-size experiment; it does not establish a general dense-GEMM advantage.

The dynamic blocked Mojo control loses to Accelerate by 32.4–44.4x in prepared calls and 28.6–44.2x in allocating calls. The full-SoA packed candidate usually loses its benefit to layout and setup costs; even its prepared 8x8 kernel is slower than the ordinary-layout fixed kernel. Retain these losses as part of the experiment.

Confidence is high for the ordering of these recorded implementations on this M4 with these warm, single-thread, Float64 inputs. Evidence that could change the boundary includes a compatible Float64 library batch interface, another CPU/toolchain, a tuned generic Mojo kernel, real cold/strided workloads, or an integrated public `mojj` API whose dispatch and ownership costs erase the small-kernel margin.

Captured 2026-11-30T20:32:53.398122+00:00 through 2026-11-30T20:33:27.781176+00:00; Mojo 1.1.0 (8189361e); macOS-27.2.1-arm64-arm-64bit-Mach-O. Nine fresh-process samples per row. Measurements use the exact source and binary hashes in [the manifest](results/manifest.json). All 1,332 timing rows passed full final-output comparison (177,043,752 compared cells across rows), plus guard/tail checks in every process. No performance rows were discarded.

## Ordinary-layout fixed kernels

Values below are median nanoseconds **per matrix**. Speedup is Accelerate median divided by Mojo median; values above 1 favor Mojo. Both paths receive the same AoS inputs and overwrite the same number of output cells. Allocating calls include fresh output and prior-result destruction.

| Size | Batch | Prepared Mojo ns/matrix | Prepared Accelerate ns/matrix | Speedup | Allocating Mojo ns/matrix | Allocating Accelerate ns/matrix | Speedup |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 3x3 | 1 | 4.01 | 51.35 | 12.81x | 47.34 | 87.21 | 1.84x |
| 3x3 | 4 | 3.83 | 42.88 | 11.18x | 15.71 | 53.07 | 3.38x |
| 3x3 | 16 | 3.76 | 41.12 | 10.94x | 6.84 | 44.64 | 6.53x |
| 3x3 | 64 | 4.06 | 40.28 | 9.91x | 5.37 | 41.41 | 7.71x |
| 3x3 | 256 | 4.05 | 40.85 | 10.09x | 4.87 | 40.29 | 8.27x |
| 3x3 | 1,024 | 4.95 | 40.30 | 8.14x | 5.77 | 41.03 | 7.11x |
| 3x3 | 4,096 | 4.84 | 40.60 | 8.40x | 5.28 | 41.16 | 7.80x |
| 3x3 | 16,384 | 4.99 | 40.62 | 8.14x | 5.30 | 40.85 | 7.71x |
| 8x8 | 1 | 35.20 | 75.65 | 2.15x | 78.60 | 122.12 | 1.55x |
| 8x8 | 4 | 33.54 | 71.04 | 2.12x | 47.75 | 87.81 | 1.84x |
| 8x8 | 16 | 33.04 | 69.93 | 2.12x | 40.22 | 78.38 | 1.95x |
| 8x8 | 64 | 32.91 | 69.29 | 2.11x | 37.53 | 74.80 | 1.99x |
| 8x8 | 256 | 37.37 | 72.14 | 1.93x | 40.89 | 76.43 | 1.87x |
| 8x8 | 1,024 | 37.11 | 71.57 | 1.93x | 39.90 | 74.22 | 1.86x |
| 8x8 | 4,096 | 65.67 | 81.05 | 1.23x | 68.12 | 83.01 | 1.22x |
| 8x8 | 16,384 | 39.37 | 72.39 | 1.84x | 39.98 | 75.20 | 1.88x |

The 8x8 batch-4,096 point has a smaller margin than its neighboring batch sizes: prepared Mojo ranges from 230–300 us per batch and Accelerate from 313–343 us. Its median speedup is 1.23x; every paired sample still favors Mojo. Cache effects are plausible but were not isolated, so no causal cache claim is made.

## Packing and layout cost

The full-SoA candidate has cell planes separated by the padded batch stride. It was tested as written and was not tuned after inspecting timings. Its large-stride slowdown is an observation, not a proof that packing or batch SIMD is inherently unsuitable. An AoSoA layout is an untested follow-up.

| Size | Batch | Prepared SoA vs Accelerate | Allocating SoA vs Accelerate | Pack two inputs ns/batch | Unpack output ns/batch |
| --- | ---: | ---: | ---: | ---: | ---: |
| 3x3 | 1 | 4.72x | 0.36x | 47 | 4 |
| 3x3 | 4 | 15.57x | 0.92x | 23 | 14 |
| 3x3 | 16 | 14.20x | 1.70x | 92 | 42 |
| 3x3 | 64 | 10.92x | 2.50x | 323 | 153 |
| 3x3 | 256 | 11.17x | 2.66x | 1339 | 606 |
| 3x3 | 1,024 | 3.65x | 1.86x | 4799 | 2361 |
| 3x3 | 4,096 | 1.50x | 0.97x | 37083 | 9361 |
| 3x3 | 16,384 | 0.99x | 0.95x | 169333 | 36889 |
| 8x8 | 1 | 0.32x | 0.15x | 300 | 18 |
| 8x8 | 4 | 1.19x | 0.49x | 143 | 84 |
| 8x8 | 16 | 1.07x | 0.50x | 627 | 348 |
| 8x8 | 64 | 0.83x | 0.45x | 2197 | 1410 |
| 8x8 | 256 | 0.43x | 0.30x | 10167 | 5567 |
| 8x8 | 1,024 | 0.19x | 0.15x | 76143 | 47714 |
| 8x8 | 4,096 | 0.10x | 0.10x | 310000 | 234000 |
| 8x8 | 16,384 | 0.14x | 0.11x | 1428000 | 895000 |

The 3x3 SoA batch-16,384 prepared case varies substantially (368–1,003 us per batch; IQR 389–895 us). Its 0.99x median ratio is inconclusive. The ordinary-layout 3x3 kernel remains about 8.14x faster than the library loop at that batch size.

## Large runtime-dimension controls

Values are median microseconds per complete GEMM. The final column is Mojo time divided by Accelerate time, so values above 1 favor Accelerate.

| M,K,N | Scope | Mojo us | Accelerate us | Accelerate advantage |
| --- | --- | ---: | ---: | ---: |
| 128,128,128 | prepared | 343.0 | 10.0 | 34.30x |
| 128,128,128 | allocating_aos_wrapper | 343.0 | 12.0 | 28.58x |
| 512,512,512 | prepared | 25245.0 | 605.0 | 41.73x |
| 512,512,512 | allocating_aos_wrapper | 25403.0 | 613.0 | 41.44x |
| 1024,1024,1024 | prepared | 227083.0 | 5111.0 | 44.43x |
| 1024,1024,1024 | allocating_aos_wrapper | 226779.0 | 5130.0 | 44.21x |
| 64,1024,128 | prepared | 1361.0 | 42.0 | 32.40x |
| 64,1024,128 | allocating_aos_wrapper | 1362.0 | 43.0 | 31.67x |
| 512,64,768 | prepared | 4085.0 | 111.0 | 36.80x |
| 512,64,768 | allocating_aos_wrapper | 4095.0 | 127.0 | 32.24x |

## Library-batch and scope limits

The inspected macOS 27 SDK public BLAS headers have no GEMM batch declaration. BNNS provides tensor-batched matrix multiplication but no Float64 type in its exposed data-type enum; the BNNSGraph header also has no Float64 contract. The baseline is therefore explicitly named `accelerate_dgemm_loop`. See [the SDK evidence](results/sdk-interfaces.json). These results cannot be used to claim that Mojo beats a true Float64 Accelerate batch API.

No production code changed. The allocating wrapper is an experiment function, not an integrated `mojj` API. `pixi run test`, `demo`, and `package-smoke` were skipped because the change is entirely under this experiment directory. Float32, multithreading, another machine, cold caches, exceptional floating-point values, arbitrary strides, accumulation/scalars other than alpha=1 and beta=0, and public-library integration were not measured. The compile log retains a deployment-target warning (Mojo object 27.2 versus link target 27.0); the recorded host is macOS 27.2.1.

[Raw timing samples](results/samples.csv), [medians/IQR/ranges](results/summary.csv), [ratio data](results/ratios.json), [reproduction and precise scopes](README.md).
