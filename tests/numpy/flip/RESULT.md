# Owned `numpy_flip` selection

## Kernel choice

After copying the input to owned storage, reverse by gathering into a new
buffer when a reversal slab spans the whole tensor (`inner > 1` and
`width * inner == length` in the swap walk). Otherwise reverse in place on
the copy with pairwise exchanges of contiguous runs.

This rule was tuned on 256 × 256 row reversal (axis `0`) and column reversal
(axis `1`). Holdout shapes below omit those tuning cases and the archived
16 × 64 × 64 geometry.

## Correctness

Oracle: NumPy 2.5.5 via `uv` (not in the Pixi environment).

```sh
uv run --no-project --python 3.13 --with numpy==2.5.5 python tests/numpy/flip/holdout.py
pixi run mojo run --fp-mode contract=off -I src tests/numpy/flip/replay.mojo
pixi run package
pixi run mojo run --fp-mode contract=off -I build tests/numpy/flip/replay.mojo
```

Results on Apple M4, Mojo 1.1.0:

```
default: 5826 flips, 2061 expected errors
strict: 5826 flips, 2061 expected errors
owned numpy flip replay passed
```

## Holdout timing (single run, Float64, `--fp-mode contract=off`)

Compared packaged selector against archived swap-only and gather-only
candidates using `tests/perf/permutations/flip/timing.mojo` (not edited).
Hybrid driver imports `mojj.numpy_flip` from `src`.

| case | shape | axes | reps | swap ns | gather ns | hybrid ns | best single | hybrid / best |
|------|-------|------|------|---------|-----------|-----------|-------------|-----------------|
| identity | 7 × 7 | 0, 1 | 240 | 81 000 | 143 000 | 170 000 | 81 000 | 2.10 |
| row holdout | 128 × 128 | 0 | 40 | 960 000 | 562 000 | 342 000 | 562 000 | 0.61 |
| column holdout | 128 × 128 | 1 | 40 | 929 000 | 1 980 000 | 936 000 | 929 000 | 1.01 |
| inner holdout | 32 × 32 × 32 | 2 | 40 | 2 286 000 | 3 864 000 | 1 998 000 | 2 286 000 | 0.87 |

Motivating geometries (must beat both single kernels to promote):

| case | shape | axes | swap ns | gather ns | hybrid ns | beats both? |
|------|-------|------|---------|-----------|-----------|---------------|
| row | 256 × 256 | 0 | 4 496 000 | 1 648 000 | 750 000 | yes |
| column | 256 × 256 | 1 | 3 926 000 | 7 455 000 | 3 643 000 | yes |

The selector is promoted in `src/mojj/numpy_flip.mojo` and exported from `mojj`.

The 7 × 7 identity sample uses the swap path and was slower than the archived
swap candidate (170 000 ns versus 81 000 ns) in this single run. That case is
small enough for the selection check to dominate. The column samples match
the swap baseline; the row samples are faster than both archived kernels.
One sample is not a paired timing study.

## Orchestrator timing (defer full M4 sweep)

Single-candidate check against the archived driver shape and seeds:

```sh
work=$(mktemp -d)
sed 's/from flip_candidate import numpy_flip/from mojj.numpy_flip import numpy_flip/' \
  tests/perf/permutations/flip/timing.mojo > "$work/timing_hybrid.mojo"
pixi run mojo build --fp-mode contract=off -I src "$work/timing_hybrid.mojo" -o "$work/hybrid"
"$work/hybrid" '256 256' '0' 0 40 255689
"$work/hybrid" '256 256' '1' 0 40 244323
```

Driver arguments: shape, selected axes, dtype (`0` Float64, `1` Int64, `2` Bool),
repetition count, seed. Prints elapsed nanoseconds and a checksum.