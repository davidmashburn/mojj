# Squared Euclidean distance

`scipy_spatial_distance_sqeuclidean(u, v)` takes two equal-length
`List[Float64]` vectors. It returns the dot product of the coordinate
differences with themselves. Empty input returns positive zero. Nonfinite
differences participate in IEEE arithmetic. For example, an infinite
difference contributes positive infinity, and a NaN difference yields NaN.

SciPy 1.18.0 computes `np.vecdot(u-v, u-v)` with one materialized difference
vector. For lengths from 2 through 2,147,483,647, Mojj calls the macOS
Accelerate LP64 dot product when available. This path builds one difference
vector. For other lengths or an unavailable provider, Mojj fuses each square
and addition in input order with no intermediate vector. Length 1 produces
the rounded square on either path.

The installed NumPy 2.5.5 macOS arm64 wheel calls Accelerate's ILP64 dot
product. On the tested Apple M4, the results below use `v = 0`,
and all coordinates of `u` after the first equal `2**485`.
[NumPy vector dot product](https://github.com/numpy/numpy/blob/v2.5.5/numpy/_core/src/umath/matmul.c.src)
and [Float64 dot-product kernel](https://github.com/numpy/numpy/blob/v2.5.5/numpy/_core/src/multiarray/arraytypes.c.src).

| Length | First coordinate | SciPy and Mojj using Accelerate, Float64 bits | Mojj sequential FMA, Float64 bits |
| --- | --- | --- | --- |
| 9 | Two representable values below `2**512` | `0x7feffffffffffffe` | `0x7feffffffffffffc` |
| 5 | One representable value below `2**512` | `+inf` | `0x7feffffffffffffe` |

For the nine-element input, summing separately rounded squares through
NumPy's pairwise sum overflows. For both inputs, reversing the coordinate
order produces positive infinity on the tested wheel and the sequential path.
Rounding and overflow classification depend on the dot-product implementation.

## Verification

The offline replay checks the typed API, the forced fallback, and the
installed provider when available. The live differential uses pinned SciPy
on input pairs of length 0 through 16,385. Cases include strided and reversed
SciPy inputs replayed in logical order as Mojo lists, near cancellation,
subnormal squares, infinity, NaN, and overflow-boundary permutations.
Default and contraction-disabled compiler runs compare non-NaN results by
bit pattern and NaNs by classification. On the tested M4, all 183 public
results matched pinned SciPy and all 183 forced-fallback results matched
Python's ordered `math.fma` under each mode. The SciPy and fallback oracles
differed on 68 cases, including 13 differences in infinity classification.
Other processors and BLAS providers may produce different results.

```sh
pixi run mojo run --fp-mode contract=off -I src tests/spatial/sqeuclidean/replay.mojo
uv run --no-project --python 3.13 --with numpy==2.5.5 --with scipy==1.18.0 python tests/spatial/sqeuclidean/compare_backends.py
```
