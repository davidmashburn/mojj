# Binary broadcasting on Apple M4

Build the same `trial.mojo` twice with pinned Mojo 1.1.0. Point `-I` at the
baseline checkout's `src` (commit `9d4f9ea`) and at the candidate's `src`,
respectively. Run `python3 tests/perf/broadcast/compare.py BASELINE CANDIDATE out.csv`.
The driver measures public Float64 addition and SciPy xlogy on positive,
nonconstant data. Each executable warms the requested operation before
timing. Inputs, repetition counts and checked sinks match within a pair.

On M4, coalescing contiguous dimensions and repeating values with zero stride
cut the median time for addition by a factor of 3.82 on the outer product
layout and 5.98 on alternating broadcast axes. Twenty leading singleton
dimensions gave 30.12×. For xlogy those ratios were 2.53×, 4.38× and 19.75×.
Equal-shape addition and xlogy were within 4% of the baseline. These are five
pairs per operation and layout on one host. [All 160 pairs](m4.csv)
