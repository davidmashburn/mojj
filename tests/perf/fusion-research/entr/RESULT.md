# Whole-array sum and mean of `scipy_special_entr`

## Outcome

Fused map–reduce for `numpy_sum of scipy_special_entr` and `numpy_mean of scipy_special_entr` landed. Bit-exact agreement between compiled (`Expr`) and eager (`_Verb` implementation) paths passed in both compiler modes.

## Correctness

Commands:

```sh
pixi run mojo run -I src tests/perf/fusion-research/entr/replay.mojo
pixi run mojo run --fp-mode contract=off -I src tests/perf/fusion-research/entr/replay.mojo
```

Coverage follows the map–reduce oracle pattern: selection guards, dtype rejection, signed zeros and subnormals, positive and negative inputs (including negative infinity from entr on negative values), infinities, quiet and signaling NaNs, NaN payload agreement and fallback, empty through 8k+ lengths, and multidimensional layout.

## Implementation notes

- `comptime _WordEntr` exposes the `Entr` scalar kernel for phrase lowering and the mapped reader.
- `_MappedUnaryRegistry` pairs `numpy_absolute` with `scipy_special_entr` for `_supports_mapped_numpy_sum`.
- `_mapped_producer_index` selects the scalar op at compile time; the existing pairwise reducer and NaN-payload guard are unchanged.

## Local timing sample

Apple Silicon host, Mojo 1.1.0 (pixi pin), seed 117, eleven blocks of 200 repetitions each, `tests/perf/fusion-research/entr/trial.mojo`.

Medians of total elapsed nanoseconds per block (lower is faster):

| Phrase | n | Case | Fused median (ns) | Eager median (ns) | Eager/fused |
| --- | --- | --- | --- | --- | --- |
| `numpy_sum of scipy_special_entr` | 65536 | finite | 42,785,000 | 58,213,000 | 1.36 |
| `numpy_sum of scipy_special_entr` | 8192 | distinct NaN payloads (fallback) | 15,176,000 | 6,537,000 | 0.43 |
| `numpy_mean of scipy_special_entr` | 65536 | finite | 41,181,000 | 56,602,000 | 1.37 |
| `numpy_mean of scipy_special_entr` | 8192 | distinct NaN payloads (fallback) | 16,314,000 | 6,929,000 | 0.42 |

Finite inputs favor the fused path. Conflicting NaN payloads take the correctness fallback; paired medians are below one because the fallback path scans payload bits before delegating to eager evaluation.