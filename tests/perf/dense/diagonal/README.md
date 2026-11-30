# Diagonal of a matrix product

This nonproduction experiment compares `diag(A dot B)` for row-major Float64
matrices `A[m,k]`, `B[k,n]` on an Apple M4 with Mojo 1.1.0 and macOS 27.2.1.
It adds no library implementation or Accelerate dependency to Mojj. Source hashes,
checkout state, build commands and thread environment are retained with each run.

The existing generic control calls the actual public
`Expr["+/ . *"].dyad(A, B)` and then extracts the diagonal. Mojj currently has no
diagonal verb, and its transpose rejects repeated axes, so extraction is a local
benchmark helper. It evaluates the whole matrix product, including off-diagonal
operations and errors.

The direct candidate computes only `min(m,n)` dot products, using Mojj's right
fold and a separately rounded product (`--fp-mode contract=off`). A singleton
starts from its product, preserving negative zero. Its experimental public
wrapper checks Float64 dtype, matrix rank, contracted dimensions and complete
backing storage; unsupported cases use the generic control. The prepared version
requires validated, nonempty inputs and writes into an existing output list.

The Accelerate control calls CBLAS `dgemm` through a small local C bridge and
extracts the diagonal. It computes and stores all `m*n` outputs. Public timings
include shape/storage checks, output allocation, zero initialization and noun
wrapping. Prepared timings reuse the full matrix and diagonal buffers. No input
conversion or packing occurs: every method begins with the same Float64 nouns.

## Measured results

The original run retained 12 samples per method, shape and scope. These are
medians in microseconds; shapes are `(m,k,n)`. The original direct timing omits
the NaN-result fallback described below.

| Shape | Scope | Current generic | Direct right fold | Accelerate GEMM |
|---|---|---:|---:|---:|
| 4,4,4 | public | 15.314 | 0.089 | 0.147 |
| 16,16,16 | public | 480.786 | 0.413 | 1.049 |
| 64,64,64 | public | 24,257.857 | 5.508 | 2.732 |
| 128,32,64 | public | 24,613.429 | 2.832 | 2.916 |
| 32,128,64 | public | 24,500.143 | 5.523 | 2.283 |
| 4,4,4 | prepared | 14.932 | 0.026 | 0.033 |
| 16,16,16 | prepared | 489.821 | 0.352 | 0.183 |
| 64,64,64 | prepared | 24,446.714 | 5.472 | 1.426 |
| 128,32,64 | prepared | 25,240.929 | 2.808 | 1.530 |
| 32,128,64 | prepared | 24,459.786 | 5.447 | 1.363 |

**Generic rows labeled prepared still allocate all product temporaries, matrix
output and extracted diagonal.** There is no prepared generic kernel in the
current API. The labels identify a matched timing block with prepared candidate
and BLAS buffers, not equal allocation behavior.

At 64 square, direct public calls are approximately 4,418 times faster than the
current noun-heavy matrix product, while GEMM is another factor of two faster
than the unguarded direct scalar loop. This is a measurement of these paths and
fixtures on this host, not a general claim that quadratic diagonal work loses
to cubic GEMM. The rectangular public results also show allocation overhead can
reverse the ordering seen with prepared buffers. The 16-square public GEMM
samples range from 0.533 to 1.167 microseconds; the raw variability is retained.

[Original samples](results/samples.csv), [summary](results/summary.csv),
[environment](results/environment.json), [correctness](results/correctness.csv).

The separate follow-up retains the original measurements and compares public
calls with and without the NaN-result guard. It also checks larger square
matrices without running cubic generic multiplication there. Medians in
microseconds:

| Shape | Direct right fold | Direct with NaN guard | Accelerate GEMM |
|---|---:|---:|---:|
| 4,4,4 | 0.099 | 0.104 | 0.154 |
| 16,16,16 | 0.423 | 0.427 | 0.886 |
| 64,64,64 | 5.426 | 5.491 | 2.747 |
| 128,32,64 | 2.831 | 2.872 | 3.109 |
| 32,128,64 | 5.464 | 5.453 | 2.599 |
| 256,256,256 | 87.772 | 87.647 | 80.265 |
| 512,512,512 | 349.607 | 349.500 | 631.679 |
| 1024,1024,1024 | 1,474.214 | 1,497.786 | 5,427.214 |

GEMM's lead has disappeared by 512 square. At 1024 square, guarded direct is
about 3.62 times faster by the ratio of medians. The output guard's cost is
small in these finite-input measurements: at 1024 the median paired overhead
is 0.2%, while the ratio of independently computed medians gives 1.6%. This
difference and the min/max samples argue against a precise overhead claim.
NaN-containing diagonals intentionally pay for both the attempted direct work
and a generic fallback; fallback timings were not measured.

[Extended samples](extended-results/samples.csv),
[summary](extended-results/summary.csv),
[environment](extended-results/environment.json),
[all-output correctness](extended-results/correctness.csv),
[exceptional checks](extended-results/competing-exceptional.csv).

## Exceptional values and errors

The unguarded direct candidate matches every finite fixture bit for bit but is
**not a general bit-preserving Float64 replacement**. A separate probe with
competing NaN payloads, signaling NaNs and infinities found 82 mismatches among
128 diagonal outputs. Accelerate had 58 mismatches. The first failing assertion
is preserved in [the initial log](results/competing-exceptional-initial-failure.log).
Right-fold arithmetic order alone does not ensure matching NaN payload selection
through separately compiled scalar operations.

The separate `guarded.mojo` wrapper checks the computed diagonal for NaNs and
falls back to the full generic operation if any occur. It scans the output,
without scanning all input cells. This preserved every bit in the 128-output
exceptional probe and in 12 outputs from finite values whose intermediate
products or sums overflow. The same tests check that off-diagonal integer
overflow, missing off-diagonal backing storage and contracted-axis errors still
raise, and that zero-width products retain the generic result. These cases
exercise the existing dtype, shape and storage fallback before the result guard.

Accelerate is a numerical control with different semantics. A cancellation case
`[1e16,-1e16,1] dot [1,1,1]` produces `0` with generic/direct and `1` with GEMM.
A singleton `[-0] dot [1]` preserves negative zero in generic/direct and returns
positive zero in GEMM. The finite accuracy check uses
`abs(actual-reference) <= 1e-11*(1+abs(reference))`, and tests every output.
No tolerance claim extends to NaNs, infinities or cancellation-sensitive inputs.

The guard concerns noun values and Mojj errors. Floating-point status flags are
not exposed by this noun API and were not checked; skipping off-diagonal work
can change them. This experiment does not establish equivalence for callers
that observe those flags independently, custom cell/reduction verbs, or other
dtypes.

## Memory and work

Excluding shared input storage, explicit typed buffers require `8*min(m,n)`
bytes for direct output and `8*(m*n+min(m,n))` for GEMM plus extraction. Prepared
calls retain these buffers across calls. Generic matrix evaluation additionally
builds `k*n` scalar nouns for each output row and assembles intermediate arrays;
the full matrix output alone requires `8*m*n` bytes. These are source-level
buffer descriptions, not an allocation-count or total peak-memory measurement.

Separate fresh processes record `getrusage(RUSAGE_SELF).ru_maxrss` before input
construction, after inputs and after one public call. At 64 square the peaks
were 13.94 MB generic, 11.98 MB direct and 12.08 MB GEMM. Relative to the input
high-water marks the increases were about 2.00 MB, 32.8 kB and 131.1 kB. RSS
includes runtime initialization, allocator pages and Accelerate internals and
cannot isolate exact live allocation sizes. [Raw RSS measurements](results/memory.csv).
At 1024 square, the direct typed output is 8 KiB versus 8.008 MiB for the
GEMM matrix plus extracted diagonal. Large-size RSS and guarded-fallback peak
memory were not measured.

## Protocol and reproduction

Run the original experiment from the repository root:

```sh
python3 tests/perf/dense/diagonal/run.py
```

Run the additional guarded-public and large-size experiment:

```sh
python3 tests/perf/dense/diagonal/run_extended.py
```

Both scripts build a temporary C dylib linked to Accelerate and Mojo binaries
with contraction disabled. They request one Accelerate worker through
`VECLIB_MAXIMUM_THREADS=1` and set OMP/OpenBLAS thread controls to one; actual
thread counts were not instrumented. Three warm calls precede a seven-call
calibration. Batches target about 10 ms, with at least one full cycle of seven
input perturbations. Large generic calls therefore exceed the target.

Each timed call changes `A[0]` over the same seven binary-fraction values,
makes input/output pointers observable and consumes every diagonal output.
The common update, sink and timing-loop overhead remain included. All six
method orders run twice, giving 12 interleaved samples. Methods use independently
calibrated repetition counts, each a multiple of seven. Runs are serialized
against the other dense experiments.

The extended correctness oracle independently forms every needed row/column
pair and calls existing Mojj vector dot. It checks all diagonal entries for
seven exact timed inputs and seven decimal inputs at every size through 1024
square. At small square sizes it also compares this oracle with the full
generic matrix product. Large correctness checks never execute cubic generic
matrix multiplication. Accelerate was exact on the binary-fraction fixtures;
the largest scaled decimal error was 1.67e-14, at 512 square.

These are local diagnostics, with no full project test run, Linux run,
multithread scaling, allocator instrumentation, cold-start timing, compiler
assembly inspection or production optimizer change. Browser/UI checks do not
apply to this pure numerical experiment.

Confidence is high in these observed local results and the demonstrated NaN
payload counterexample. Confidence in a general optimization policy is lower:
different hardware/compiler results, broader adversarial fixtures or a contract
that includes floating-point status flags could change the recommendation.
