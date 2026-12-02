# Valid short convolution

The dyad `((# @ [) ]\ ]) (+/ . *) (|. @ [)` takes the kernel on the left and signal on the right. The first fork takes all overlapping windows of the kernel length. The inner product multiplies each window by the reversed kernel and sums its products. The phrase compiles through public `Expr`. The handwritten Mojo comparison walks the signal once per output position and indexes the kernel backwards.

Both take prepared rank-one float64 Nouns and return a newly allocated rank-one float64 Noun. Kernel reversal, window formation and output allocation are in the timed call. The phrase collects individual window Nouns and assembles an output-by-width matrix in `_segments_dyad` and `_assemble` in `src/mojj/array_modifiers.mojo`. The direct loop allocates its result list with final capacity. Allocation counts and time attributable to particular allocations were not measured.

## Reproduction

From the repository root, run `python tests/perf/convolution/run.py` with NumPy installed and Pixi on PATH. The script builds the pinned Mojo compiler's optimized default executable with FP contraction disabled, compares every output against NumPy, then overwrites `measurements.csv`. The recorded run used Apple M4, macOS 27.2.1, Mojo 1.1.0 (8189361e), NumPy 2.5.5 and repository base b4eac7b.

The oracle uses `numpy.convolve(signal, kernel, "valid")` for positive widths up to the signal length. A kernel longer than the signal yields an empty vector under our signal-first window definition, including for empty signals. NumPy swaps operands for longer kernels and rejects empty operands, so these two checks use an explicit empty-vector oracle. Other checks cover equal lengths, unit width, the nine measured cases, rank and exact values for binary-fraction fixtures. The harness rejects an empty kernel before dispatch. Floating-point reassociation, NaNs, overflow, and other dtypes were outside this trial.

## Results

Median microseconds per complete call, seven samples per implementation and shape. Each fresh sample process warmed its path once, then varied the first input element, accumulated one output and kept the result pointer observable. Implementations alternated order across samples and ran different repetition counts to amortize timing overhead. The oracle also checked the accumulated first element for every timed block. Setup, process startup and oracle execution were outside timing. No CPU pinning or frequency controls were applied.

| Signal | Width | Phrase (µs) | Direct (µs) |
|---:|---:|---:|---:|
|32|3|18.69|0.176|
|32|7|22.38|0.324|
|32|15|20.80|0.411|
|1024|3|567.10|4.55|
|1024|7|716.79|9.48|
|1024|15|951.63|20.08|
|8192|3|4613.00|33.78|
|8192|7|6016.50|76.96|
|8192|15|7974.50|162.51|

The existing grammar expresses the operation. The direct loop was about 47–137× faster on these shapes. For a throughput-sensitive float64 path, the next experiment is evaluating this exact expression without materializing its window matrix, checking its floating-point reduction order against current Mojj behavior. This trial establishes a performance gap on one machine and these exact fixtures. It does not isolate its causes or establish a general-purpose convolution dispatch threshold.
