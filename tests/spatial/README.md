# SciPy spatial distances

The typed functions take two equal-length `List[Float64]` vectors and return one
`Float64`. Call them through `import mojj as jj`, for example
`jj.scipy_spatial_distance_euclidean(u, v)`. Each signature accepts unweighted
vectors. Length mismatches raise, including a singleton paired with a longer
vector. This narrows SciPy's input domain to the vector API supported here.

| Function suffix after `scipy_spatial_distance_` | Calculation | Empty vectors |
| --- | --- | --- |
| `cityblock` | Sum of absolute coordinate differences | +0 |
| `euclidean` | Square root of the sum of squared differences | +0 |
| `chebyshev` | Largest absolute coordinate difference | Raises |
| `canberra` | Sum of absolute differences divided by the sum of coordinate magnitudes at each position | +0 |
| `braycurtis` | Sum of absolute differences divided by the sum of absolute coordinate-wise sums | NaN |

SciPy 1.18.0's Euclidean distance rejects a nonfinite difference, including
overflow of the subtraction of two finite coordinates. With finite differences,
squaring and summation can overflow to infinity or underflow to zero.
Chebyshev uses Python's ordered maximum. A first NaN persists and later NaNs
are skipped. Canberra drops every NaN quotient, including `0/0` and
`inf/inf`. Bray-Curtis produces NaN for `0/0` and positive infinity for a
positive numerator divided by zero.

The shared contiguous reduction reads transformed terms directly from both
input buffers. Bray-Curtis reduces the numerator and denominator separately.
Euclidean scans the differences again when its squared sum is nonfinite.

## Offline replay

From the repository root, run the checked-in cases with the pinned Mojo compiler.

```sh
pixi run mojo run --fp-mode contract=off -I src tests/spatial/replay.mojo
```

The generator records Float64 bit patterns from NumPy 2.5.5 and SciPy 1.18.0.
The replay checks every non-NaN result bit-for-bit, including signed zero,
and compares NaNs by classification. The generator also checks the signed
finite example against independent rational formulas. Inputs cover reduction
boundaries at 8 and 128 and longer vectors through 16,385 coordinates.

```sh
uv run --no-project --python 3.13 --with numpy==2.5.5 --with scipy==1.18.0 python tests/spatial/generate.py --check
```

Omit `--check` to regenerate the replay. The optional
`--probe-sqeuclidean` flag compares SciPy's vector dot product with a sum of
rounded squares on nine finite coordinates. On the tested macOS arm64 SciPy
wheel, the dot product returns `1.7976931348623155e308` while the sum
overflows to infinity. The typed squared Euclidean
distance uses a dot product. Its result depends on the available provider.
[Squared-distance examples and reference checks](sqeuclidean/README.md)
