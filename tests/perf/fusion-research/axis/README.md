# Axis reduction from a virtual matrix

The experiment feeds row-broadcast addition followed by first difference directly into the same Float64 consumer as native Mojj sum. A source implements `at(index)` over the logical C-order result. Contiguous reduction groups the logical values in the existing eight-lane, 128-element pairwise kernel. Strided reduction adds in input order. The reducer accepts the logical stride even when the producer maps reads into transposed backing storage. The source must have valid dimensions and bounds before any reads.

Both schedules return an owned vector. For a 512 × 128 input differenced along columns, the eager schedule allocates 65,536 Float64 elements for the addition and 65,024 for the difference. The fused schedule allocates neither intermediate. These counts come from the code. Peak process memory was not measured. Additions at interior neighboring positions can be recomputed.

## Correctness

The program checks both difference axes crossed with both sum axes at input lengths 0, 1, 2, 7, 8, 9, 127, 128, 129, 130 and 257 in both orientations. Dense and physically transposed sources represent the same logical input as a normalized owned noun. Fixtures include cancellation, signed zeros, infinities, and NaNs. All 184 output vectors match native eager shape and bits, including NaN bits. An independent NumPy 2.5.5 run passed 6,595 bitwise comparisons and 17 NaN classification checks across those vectors. Its oracle normalizes source storage before the operations, as Mojj's owned nouns do. These fixtures cover a bounded set of dimensions and value patterns.

## Timing

Median microseconds per call for a 128 × 128 dense matrix on Apple M4, macOS 27.2.1, Mojo 1.1.0 (8189361e), based on checkout b4eac7b with the array pilot and source extraction present. Seven blocks alternate timing order. Input generation and correctness comparisons run outside the timer. Each iteration mutates the first input value and consumes an element of the returned vector. The probe exercises validated native eager kernels and a hand-selected fused kernel with pre-established geometry. It excludes Python conversion, plan binding, generic shape validation on the fused path, and planner overhead.

| Difference axis | Sum axis | Eager µs | Fused µs |
| ---: | ---: | ---: | ---: |
| 0 | 0 | 83.54 | 46.04 |
| 0 | 1 | 87.25 | 48.33 |
| 1 | 0 | 85.38 | 49.33 |
| 1 | 1 | 84.96 | 48.46 |

The fused median was lower for each of the twelve tested combinations of shape and axes. All 168 block observations, including repetition counts, total nanoseconds and checksums, are in [samples.csv](samples.csv). Transposed sources were checked for correctness only. Reproduce from the repository root:

```sh
pixi run mojo run --fp-mode contract=off -I src tests/perf/fusion-research/axis/probe.mojo >/tmp/mojj-axis-cases.csv
uv run --python 3.13 --with numpy==2.5.5 python tests/perf/fusion-research/axis/oracle.py /tmp/mojj-axis-cases.csv
pixi run mojo run --fp-mode contract=off -I src tests/perf/fusion-research/axis/timing.mojo
```
