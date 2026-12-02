# Float64 minimum and maximum

`numpy_min` and `numpy_max` reduce all atoms or one signed axis of an owned
Float64 noun. `keepdims=True` retains each reduced axis at length one.
Scalars accept axis 0 or −1 and stay scalar. A selected axis of length zero
raises because these reductions have no identity, including when the output
shape also contains a zero. Reducing the length-three axis of a shape
`(0, 3)` array succeeds and produces shape `(0,)`. The available arguments
are the noun, optional axis, and keyword-only `keepdims`.
[NumPy minimum](https://numpy.org/doc/2.5/reference/generated/numpy.min.html)
and [NumPy maximum](https://numpy.org/doc/2.5/reference/generated/numpy.max.html).

When both signs of zero occur at the extremum, Mojj returns −0 for minimum
and +0 for maximum. A singleton preserves every input bit. A longer lane
with NaNs returns the sign and payload of its first logical NaN and sets the
quiet bit. Ordinary finite numbers and infinities select an actual input
value with no rounding.

NumPy's selected zero sign and NaN representation depend on processor
instructions and the order of its SIMD reduction. On the tested NumPy
2.5.5 arm64 wheel, the minimum of `[-0., +0.]` is −0. Under Rosetta with
the x86-64 wheel's baseline dispatch, it is +0. For a 17-value vector with
two different quiet NaNs at indices 2 and 3 and zeros elsewhere, the arm64
wheel returned the second payload, the x86-64 wheel returned a canonical
NaN, and Mojj returned the first payload.
[NumPy 2.5.5 scalar and SIMD extremum loops](https://github.com/numpy/numpy/blob/v2.5.5/numpy/_core/src/umath/loops_minmax.dispatch.c.src).

## Verification

The differential checked 6,560 reductions per compiler mode, including 2,848
expected axis or empty-input errors and 18,432 output atoms. Shapes included
scalars, empty axes, strided reduction lanes and lengths on either side of
2, 8, 16, 32, 64, 128 and 8,192. The input families included signed zeros,
subnormals, infinities, random binary64 words, repeated equal extrema, and
competing signaling and quiet NaNs.

| NumPy 2.5.5 oracle | Differences in ordinary finite values or infinities | Differences in zero sign | Differences in NaN bits |
| --- | ---: | ---: | ---: |
| macOS arm64 (NEON) | 0 | 0 | 572 |
| macOS x86-64 (Rosetta, X86_V2) | 0 | 872 | 4,748 |

The tested Mojo 1.1.0 executables were native arm64. Default and
contraction-disabled builds each matched the independent bit-order oracle,
shape and error checks exactly. Both agreed with both NumPy wheels on NaN
classification. Native x86-64 Mojo execution remains unverified.

```sh
pixi run mojo run -I src tests/numpy/extrema/replay.mojo
uv run --no-project --python 3.13 --with numpy==2.5.5 python tests/numpy/extrema/compare_backends.py
```
