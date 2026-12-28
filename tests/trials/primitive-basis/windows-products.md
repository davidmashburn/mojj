# Convolution and correlation from window products

[windows-products.mojj](windows-products.mojj) constructs full real
convolution and valid real correlation from padded windows, elementwise
products and row sums. It agrees with the bare dyadic `numpy.convolve`
and `numpy.correlate` on an exact-arithmetic domain; it does not establish
a replacement for arbitrary Float64 inputs.

Both inputs must be nonempty Float64 vectors. A sufficient domain for
bitwise agreement is integer-valued input atoms satisfying
`(sum abs x) * (sum abs y) <= 2^53`, with every returned exact overlap
sum nonzero. The bound makes every product and every partial sum exact
under any summation order; the nonzero condition avoids claiming a
provider-independent sign for a zero dot product. Positive integer
inputs within the bound automatically satisfy both conditions. Successful
allocation and representable array sizes are also required. The signed
fixtures satisfy the same bound and have nonzero returned overlaps.

## Pad, slide, multiply, sum

```text
padding is ((decrement of tally) of right) reshape 0.0:
padded is padding append (left append padding)
windows is (tally of right) (identity prefix) padded
sumFromLeft is (plus insert) of reverse
fullCorrelation is (sumFromLeft rank 1) of (windows (times rank 1) right)
fullConvolution is left fullCorrelation (reverse of right)
trim is decrement of (minimum bind tally)
validCount is increment of abs of (minus bind tally)
validCorrelation is validCount take (trim drop fullCorrelation)
```

For input lengths `n` and `m`, add `m-1` zeros to each end of the left
input. `m identity prefix` lists its `n+m-1` windows of width `m`.
`times rank 1` multiplies each row by the right input. This rank is
necessary because ordinary array agreement matches leading dimensions.
Each nonempty row is then summed from left to right. `insert` itself
folds from the right, so the phrase reverses the products first. Unlike
the native fused loop, this reduction starts with the first product;
the stated exact, nonzero-result domain makes the missing zero seed
irrelevant.

Reversing the right input before these steps gives full convolution,
with length `n+m-1`. For valid correlation, drop `min(n,m)-1` values
from the full correlation and take `abs(n-m)+1`. The crop works in both
length orders: `[1,3,8]` correlated with `[2,-1]` gives `[-1,-2]`, and
exchanging the inputs gives `[-2,-1]`. Equal lengths give a length-one
vector. A length-one right input scales the left input; a length-one
left input reverses that order for correlation.

The native [signal implementation](../../../src/mojj/numpy_signal.mojo)
swaps inputs only when the left one is shorter. Equal lengths retain
the left input as the signal. Convolution reverses the selected kernel;
correlation instead reverses the output after a swap. The padded phrase
keeps its original argument order. Its exact-arithmetic domain makes
these different multiplication and accumulation orders agree.

## Floating arithmetic boundary

The native implementation uses forward fused multiply-add for complete
overlaps with kernels of at most eleven values. Partial overlaps and
larger kernels can use BLAS `ddot`; without that provider they use the
fused loop. The phrase materializes products and adds them separately,
including zero padding. It cannot promise the same rounding outside the
domain above.

For an equal-length correlation, take
`x = [1.0, 1.0000000074505806]` and
`y = [-1.0, 0.9999999925494194]`. The second pair is exactly
`(1+2^-27) * (1-2^-27)`. The separate product rounds to one, so
`validCorrelation` returns positive zero. The native fused loop first
accumulates minus one, then returns `-2^-54`. Reversing `y` makes the
same discrepancy appear in the middle of full convolution. This is an
arithmetic boundary, independent of whether BLAS is installed.

The fixtures cover signed exact values, both length orders, equal lengths,
singleton vectors, partial full-convolution overlaps and a twelve-value
kernel. They include independent expected vectors. They do not exercise
the rounding counterexample, invalid inputs, signed-zero results,
infinities, NaNs or the typed API's `SAME` and nondefault modes. The
construction adds no validation for those cases.

`prefix` and `rank` remain leaves, and the construction materializes a
window table. This trial makes no minimal-basis or performance claim.
