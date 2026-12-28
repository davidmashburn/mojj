# Scale before squaring

[The trial](hypotenuse.mojj) rewrites the length of two perpendicular
sides using the larger magnitude as a unit.

```mojj
xMagnitude is numpy.absolute of left
yMagnitude is numpy.absolute of right
short is xMagnitude numpy.minimum yMagnitude
long is xMagnitude numpy.maximum yMagnitude
nonzeroScale is right plus (equal bind 0.0)
ratio is short divide (nonzeroScale of long)
hypotenuse is long times (sqrt of increment of square of ratio)
```

Only the ratio gets squared. The final two blocks show why this matters.
Squaring the smaller example directly yields zero, and squaring the
larger one yields infinity. Their lengths are representable.

For finite Float64 pairs with a zero side the ratio is zero. Adding one
to a zero denominator keeps the all-zero pair defined and preserves a
positive zero length. Otherwise take magnitudes `3t` and `4t` in either
order, with positive `t` and all three lengths `3t`, `4t` and `5t` exactly
representable. The ratio is 3/4, its square is 9/16, and the square root of
25/16 is 5/4. All intermediate operations are exact on this domain.
The fixtures include a subnormal unit and a unit of 2^1021.

The assertions compare both evaluations with the platform's
[libm hypot wrapper](../../../src/mojj/numpy_arrays.mojo) and include
independent lengths. The arithmetic argument concerns the construction.
It does not establish correct rounding by every libm. General ratios can
round at several stages. Infinities, NaNs, arbitrary broadcasting and
invalid inputs are outside this check.
