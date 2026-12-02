# Stable sort comparison

From the repository root run `python3 tests/perf/sort/compare.py /tmp/sort.csv`.
The driver builds the public implementation and a test-only copy with
`plain-merge.patch` applied. Both use the same bounds checks, output
allocation, lane traversal and numeric ordering. The reference starts merges
with singleton runs for every dtype. The public code first insertion-sorts
short numeric runs and counts the two Bool buckets.

The runner randomizes the order of each pair and the order of cases within
each block. Both programs use the same generated input and perform one warmup
of the requested operation before timing. Each CSV row records elapsed
nanoseconds for all repetitions, the program that ran first, and the checked
sink sampled from the result of each repetition. The sort correctness suite
separately checks complete outputs and indices.

On Apple M4 with the pinned Mojo release, all 160 paired sinks matched. For
128 × 64 Float64 input the median plain/public time ratios across the five
blocks ranged from 1.15 to 1.84 across the row/column, distribution and
operation combinations. The Bool ratios for those shapes ranged from 10.82 to
17.58. Seven-element Float64 inputs ranged from 1.06 to 1.12. See
[m4.csv](m4.csv) for individual measurements.
