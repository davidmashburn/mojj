# Native Linux single-pass reader replay

This correctness experiment runs against the product source at `5043369`. Each compiler mode compares 107,436 eager and direct bit patterns across three maps (log-expit, entropy and absolute value), two reductions (sum and mean), and 18 vector lengths. It also compares a deliberately out-of-line reader. The Float64 fixtures include competing NaN signs, payloads and signaling states at pairwise boundaries.

The Ubuntu job uploads each transcript and summary. A completed job can provide a counterexample. Any positive `direct_mismatches` count falsifies bitwise equality of the direct reader on these builds. Zero bounds the claim to the executed fixtures and compiler. The first and last NaN shortcuts and the out-of-line reader have separate counters. The experiment measures correctness only. Production dispatch remains held.
