# Float64 GEMM experiments on Apple Silicon

This is an isolated performance experiment. It adds no dense-array API or
production kernel. All operands and outputs are `Float64`, and every operation
is `C = A @ B` (`alpha=1`, `beta=0`). Each matrix has independent data. Matrices
are contiguous and row-major; there are no transposes, shared weights, or
strided input views in the timed cases.

From the repository root:

```sh
python3 tests/perf/dense/gemm/run.py --phase smoke --output tests/perf/dense/gemm/smoke-evidence
python3 tests/perf/dense/gemm/run.py --phase measure --samples 9 --output tests/perf/dense/gemm/results
```

Use an otherwise idle machine, and serialize this run with other performance
work. The runner builds with the repository's pinned Mojo through Pixi, uses
`-O3 --fp-mode contract=off`, and links its experiment-only C shim against
Accelerate. Generated objects and executables live under `/tmp/mojj-dense-gemm`.
No Python or subprocess work is inside a sample timer. Each sample uses a fresh
process; kernel order and scope order rotate with the sample index. Two calls
warm each measured path. The CSV retains repetitions and total elapsed time as
well as amortized nanoseconds per call. The `smoke` mode uses one repetition,
so its timings are only execution evidence.

Accelerate is explicitly placed in single-thread mode using
`BLASSetThreading(BLAS_THREADING_SINGLE_THREADED)`, and its selected mode is
queried with `BLASGetThreading` in every process. Mojo kernels are synchronous
and single-threaded. The runner additionally supplies
`VECLIB_MAXIMUM_THREADS=1` and `OMP_NUM_THREADS=1`. Accelerate may still use its
normal processor-specific matrix hardware; single-thread mode is not a ban on
specialized execution units.

## Kernels and API boundary

`mojo_fixed_aos` specializes the matrix dimension at compile time. The 3x3
kernel unrolls scalar output dot products. The 8x8 kernel unrolls four-wide SIMD
across contiguous output columns. Both accept ordinary AoS batches.

`mojo_fixed_soa4` packs each matrix cell across four independent matrices and
uses explicit four-wide SIMD in that batch dimension. Batch counts are rounded
up to a multiple of four and padded with zero. Packing and unpacking are real
work, measured separately and included in its allocating AoS wrapper.

`mojo_generic_blocked` is a runtime-dimension kernel using 32-element cache
tiles and four-wide SIMD across output columns, with scalar column tails. It
is a practical bounded control, not a claim about the fastest possible Mojo
GEMM. No matrix sizes were changed in response to the measured results.

`accelerate_dgemm_loop` crosses the Mojo/C boundary once for the complete batch,
then invokes ordinary `cblas_dgemm` for each matrix in a C loop. It uses the
modern `ACCELERATE_NEW_LAPACK` ABI. This is explicitly a loop baseline, not an
Accelerate batched GEMM API.

The current macOS 27 SDK's `cblas.h`, `cblas_new.h`, and `blas_new.h` expose
ordinary GEMM declarations. A search of the installed Accelerate/vecLib headers
found no declaration with both `gemm` and `batch`. BNNS does expose the true
tensor-batched `BNNSMatMul` operation, but its published data-type enum has
Float16, Float32, and BFloat16, with no Float64 type. The newer BNNSGraph header
was also inspected for the Float64 contract. This experiment keeps the
Float64 requirement rather than treating a Float32 library operation as a
matched comparison. `results/sdk-interfaces.json` retains header identities,
relevant declaration locations, and the search outcome. The scope of that
absence claim is the installed SDK's public BLAS/BNNS interfaces; it is not a
claim about every Apple framework or future SDK.

## Timed scopes

- `prepared`: already allocated output; SoA operands already packed. Every
  output cell is overwritten. Accelerate's internal setup and packing remain
  inside the library call.
- `allocating_aos_wrapper`: experiment wrapper accepts AoS inputs and allocates
  fresh owned AoS output. The SoA candidate additionally allocates three packed
  buffers, packs both inputs, computes, and unpacks the output. Destruction of
  the previous result is included. This is an experiment API, not a shipped
  `mojj` public call.
- `pack_two_inputs`: transform both inputs into preallocated SoA buffers,
  including padding writes; allocations are excluded.
- `unpack_output`: transform packed output into preallocated AoS output;
  allocations are excluded.

The setup rows are components, not additive corrections to the allocating
rows: allocation/cache effects and call overhead differ. Compare prepared
with prepared and allocating with allocating.

## Coverage and validation

Small matrices are 3x3 and 8x8 at batch sizes
`1, 4, 16, 64, 256, 1024, 4096, 16384`.
Large controls `(M, K, N)` are `(128,128,128)`, `(512,512,512)`,
`(1024,1024,1024)`, `(64,1024,128)`, and `(512,64,768)`.

Each case has a separately written scalar `q,i,j,k` reference. Bounded dyadic
input values make products and sums exactly representable for all tested
sizes; exact equality is required, including the full final result from each
allocating wrapper. All output cells after every sample are checked outside
the timer. Validation is not just a checksum. Inputs are deterministic,
signed, nonconstant, and differ between matrices and operands.

Additional guarded checks exercise both fixed sizes with batch counts
`1,2,3,4,5,7,8,9,17`, unaligned input/output access, padding, and SIMD tails.
The smoke controls `(3,5,7)` and `(33,35,37)` exercise generic dimension and
tile tails. A mismatch or guard overwrite terminates the process and is not
accepted into the raw results.

`results/samples.csv` holds raw timing samples. `summary.csv`/`summary.json`
report medians, interquartile ranges, full ranges, nanoseconds per matrix,
GFLOP/s, and AoS working-set sizes. `ratios.json` defines speedup as
Accelerate median divided by Mojo median. The manifest ties results to source
and executable hashes, repository HEAD, compiler, CPU, OS, build commands,
thread control, scopes, and capture time. Build warnings are retained in
`build.log`.

These measurements do not establish semantics for NaN/Inf, arbitrary input
strides, mismatched shapes, accumulation into existing C, non-unit scalars,
multithreaded throughput, cold-cache behavior, or other hardware. No full
project test suite is needed for this isolated harness; no production source
is modified. Performance conclusions are limited to the recorded machine and
kernel implementations.
