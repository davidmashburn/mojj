# Normal probabilities through the complementary error function

[The trial](normal-tail.mojj) scales the negated input by the same rounded
constant as [the native word](../../../src/mojj/scipy_special.mojo), then
halves the complementary error function.

```mojj
scale is 0.7071067811865476 bind times
area is halve of scipy.special.erfc of scale of negate
```

Let `z` be the resulting Float64 argument to `erfc`. Two branches agree
operation for operation for Float64 inputs, including arrays.

* When `z <= 0`, both paths halve the same libm result. This covers all
  nonnegative inputs, both zeros and positive infinity.
* When `z > 26.641747557046326`, the native CDF returns positive zero.
  The complementary error function uses exactly that cutoff and halving
  its positive zero preserves it. This includes negative infinity.

For `0 < z <= 26.641747557046326`, the native word corrects the error from
rounding the scale using a residual and the derivative. At -10, -20 and
-30 the short phrase gives a smaller answer on the tested platform. The
last block checks the sign of the difference so a display rounded to a few
digits cannot hide it. For NaN the trial checks classification only.

The cutoff belongs to this implementation. Changing the scale, libm call
or correction branches would require checking the domain again.
