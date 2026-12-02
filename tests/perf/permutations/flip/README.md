# Owned axis reversal on M4

These two candidates implement flip, flipud and fliplr for owned Bool, Int64 and Float64 nouns. The swap candidate copies its input and exchanges contiguous runs. The gather candidate writes one output in destination order. Neither adds public vocabulary.

The M4 run sampled five paired blocks for each combination of layout and dtype. The median swap time divided by gather time was 2.26–2.98 for reversing the rows of a 256 × 256 matrix and 0.48–0.56 for reversing its columns. Choosing a single implementation from those two cases would give up performance on the other. The identity case also involves an owned result. [Paired observations](m4.csv)

From the repository root, use a Python interpreter with NumPy 2.5.5 for the oracle. It compares complete shapes, dtypes, Float64 bit patterns and rejected inputs in two compiler modes.

```sh
d=tests/perf/permutations/flip
python "$d/holdout.py" swap
python "$d/holdout.py" gather
work=$(mktemp -d)
pixi run mojo build -I src -I "$d/swap" "$d/timing.mojo" -o "$work/swap"
pixi run mojo build -I src -I "$d/gather" "$d/timing.mojo" -o "$work/gather"
"$work/swap" '256 256' '0' 0 40 39571
"$work/gather" '256 256' '0' 0 40 39571
```

The driver arguments are shape, selected axes, dtype (0 Float64, 1 Int64, 2 Bool), repetition count and seed. It prints elapsed nanoseconds and a checksum. The original eight geometries were 1 × 7 (axis 1), 256 × 256 (axis 0, axis 1 or both), 16 × 64 × 64 (axis 1), five axes of length 8 (even or odd axes), and four axes of length 8 (empty axis list). Compare the same seed, shape and repetitions for both candidates.
