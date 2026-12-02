# One-dimensional Float64 convolution and correlation

`numpy_convolve(a, v)` defaults to `NumpySignalMode.FULL`.
`numpy_correlate(a, v)` defaults to `NumpySignalMode.VALID`. Both take
nonempty, owned, rank-one Float64 nouns. With a longer length of `n` and
shorter length of `k`, FULL returns `n + k - 1` values, SAME returns `n`,
and VALID returns `n - k + 1`.

For example, correlating `[1, 2, 3, 4]` with `[1, 2]` in SAME mode returns
`[2, 5, 8, 11]`. Exchanging the arguments returns `[11, 8, 5, 2]`.
Cropping precedes the reversal of correlation lags. Convolution produces the
same sequence in either argument order for this example.

## Arithmetic

Mojj follows NumPy 2.5.5's split between complete overlaps of at most 11
elements and all other dot products. The small complete overlaps accumulate
with sequential fused multiply-add, starting at positive zero. Partial overlaps
visit only actual input pairs, including when the inputs contain infinity or
NaN. Convolution reverses the shorter kernel into contiguous storage once.
[NumPy overlap selection](https://github.com/numpy/numpy/blob/v2.5.5/numpy/_core/src/multiarray/multiarraymodule.c)
and [dot kernels](https://github.com/numpy/numpy/blob/v2.5.5/numpy/_core/src/multiarray/arraytypes.c.src).

When available, the macOS Accelerate LP64 dot product handles partial overlaps
and complete overlaps wider than 11. On other platforms, with an unavailable
provider, or for kernel widths beyond LP64, Mojj uses the sequential fused sum.
Reduction order can change rounding and overflow classification. For example,
a 12-element vector beginning with `[1e308, 1e308, -1e308, -1e308]` and
ending in eight zeros, correlated against twelve ones, gave zero on the tested
M4 NumPy and Accelerate paths. The fallback returns positive infinity.

The offline replay checks exact integer-valued examples, zero signs, NaN
classification, mode selection, and domain errors. For two ordinary decimal
vectors at widths 11 and 12 it uses an absolute error allowance of
`2 * k * eps * sum(abs(products))` per overlap. It also exercises a missing
provider and the checked buffer ranges around the native BLAS call.

```sh
pixi run mojo run --fp-mode contract=off -I src -I tests/numpy tests/numpy/signal/replay.mojo
uv run --no-project --with numpy==2.5.5 python tests/numpy/signal/generate.py --check
```

The checked-in oracle was generated with the macOS arm64 Accelerate wheel.
Reference bits for the decimal cases may vary with a different NumPy build.

## Backend comparison on Apple M4

`compare_backends.py` builds a Mojo command-line driver twice, with the default
compiler flags and with contraction disabled. Each build checks the public
functions against NumPy and the forced-unavailable fallback against Python
3.13's `math.fma`. Each comparison uses all 260 generated input pairs, both
functions, and all three modes. It checks every result length and every Float64
bit pattern, treating two NaNs as equal. Across 38,700 output values for each
backend and compiler setting, the tested M4 had zero mismatches. Matching
other BLAS implementations bit-for-bit is outside this comparison.

```sh
uv run --no-project --python 3.13 --with numpy==2.5.5 python tests/numpy/signal/compare_backends.py
```
