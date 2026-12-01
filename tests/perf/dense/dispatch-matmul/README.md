# Packaged matrix-product dispatch

`matmul(x, y)` multiplies contiguous rank-two Float64 Nouns. `matmul_native(x, y)` forces the native path. Inputs retain their contents and shape. Rank, dtype, shape metadata, exact storage lengths, output atom count, and output byte count are validated before unsafe kernel access or allocation. Empty inner dimensions produce zero-filled results.

On macOS, products with `m * k * n >= 40^3` request Accelerate DGEMM; smaller products use native kernels, including fixed 2-, 3-, 4-, and 8-square kernels adapted from the [earlier full-product experiment](../gemm/RESULTS.md). The comparison uses overflow-safe integer division rather than forming that product. Unsupported platforms, missing libraries or symbols, and dimensions outside the LP64 provider range fall back to native code. The explicit native function permits stable provider selection for callers who need it; Accelerate may use a different reduction order or fused arithmetic.

The threshold follows measurements through the precompiled public package. The pilot's 32-square cutoff was too low; the crossover pass found 36-square marginal and 40-square clearly favorable. The [final results](RESULTS.md) retain that boundary and the large-matrix advantage. This policy is a measured heuristic for the recorded machine, rather than a guarantee for every shape or processor.

Reproduce from the repository root:

```sh
python3 tests/perf/dense/dispatch-matmul/run.py
```

The runner creates a temporary `.mojoc` package, builds the trial against that package, and compares `jj.matmul`, `jj.matmul_native`, and the private forced-provider hook. It does not link against a C bridge or Accelerate at build time. Seven changing input pairs prevent reuse of one constant product. Every pair is checked against a complete independent scalar reference before timing any method. The bounded dyadic fixtures have exact products and sums, so validation accepts no numerical tolerance. The timer includes Noun validation, output allocation, backend policy, library loading and symbol lookup, arithmetic, and output destruction; input construction and reference validation are outside it.

Each shape has 12 paired samples. All six method orders occur twice; samples rotate the starting input variant. Calibration targets 5 ms per sample and permits one repetition for expensive products. Thread environment variables request one BLAS thread. This is a warm repeated-operation comparison; it does not measure first-call latency, strided inputs, batches, or multiple simultaneous callers.

The [final raw samples](results/samples.csv), [summary](results/summary.csv), and [environment](results/environment.json) record the source and package hashes, toolchain, hardware, commands, thread settings, and sample counts. [Pilot evidence](pilot-results/summary.csv) preserves the rejected 32-square policy; [crossover evidence](crossover-results/summary.csv) covers 36/40/44/48-square and thin cases. Runtime stderr is empty; the build log records a linker deployment-target warning, and compilation and execution succeeded. The forced-provider hook retains the normal missing-provider fallback. Provider use in these timings follows from the successful initial DGEMM availability check and all measured shapes satisfying the accepted buffer and LP64 bounds; no per-call provider telemetry was recorded.

Focused verification:

```sh
pixi run mojo run --fp-mode contract=off -I src tests/test_matmul_backend.mojo
pixi run mojo run -I src tests/test_matmul_backend.mojo
pixi run mojo build --emit object --target-triple x86_64-unknown-linux-gnu --target-cpu x86-64 --fp-mode contract=off -I src tests/test_matmul_backend.mojo -o /tmp/mojj-matmul-linux.o
```

The focused suite covers square and rectangular products, SIMD and tile tails, zero axes, malformed metadata and storage, impossible output byte size, unchanged inputs, a missing provider path through the real fallback, rejected provider buffer sizes/dimensions, exact dyadic and tolerant non-dyadic results, non-finite native arithmetic, and a subnormal result through automatic dispatch. Linux object cross-compilation checked the native-only branch. The [integration verification](../README.md#packaged-m4-dispatch) also exercised the packaged native fallback under x86-64 Linux emulation.

Mojo 1.1 has no supported mutable global storage for an owning library handle. Each provider operation therefore owns a scoped `OwnedDLHandle`, and each callable borrows that handle until the call returns. This preserves symbol lifetime without a private runtime cache or unsafe writable static storage. Repeated loader overhead is included in the threshold measurements. DGESV shares the same optional-provider module, using explicit LP64 dimensions and modern `dgesv$NEWLAPACK` with the correctly typed legacy `dgesv_` fallback.
