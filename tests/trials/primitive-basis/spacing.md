# Spacing by stepping outward once

[spacing.mojj](spacing.mojj) expresses monadic `numpy.spacing` with
`numpy.nextafter`, subtraction, and a direction built from `sign`:

```text
toward is (sign plus 0.5:) divide 0.0:
spacingFromNext is (right numpy.nextafter toward) minus right
```

Read this as “step once away from zero, then subtract the original.”
The direction uses `sign(x) + 0.5`, which is negative for negative inputs
and positive for positive inputs and either zero. Dividing by positive
zero turns those values into the required signed infinity. The half
shift avoids a separate zero mask and gives both zero signs the positive
least subnormal spacing.

The exact domain is well-formed, owned Float64 scalars and arrays whose
atoms are finite, with successful allocation and binary64 rounding to
nearest, ties to even. Shape and dtype are preserved, including empty arrays.
For nonzero finite atoms this uses the same `nextafter` call and
subtraction as the [native kernel](../../../src/mojj/numpy_unary.mojo).
For zero, `nextafter` toward positive infinity returns the native
kernel's positive least subnormal. Thus finite inputs agree bit for bit;
this includes the largest finite magnitudes, whose next values and
spacings are signed infinities.

Negative inputs have negative spacing. Above the smallest normal, an
exact power of two has an outward gap twice the inward gap. For example,
the spacing of `-1.0` is `-2^-52`, rather than the distance toward zero.
Both signs of subnormal inputs have a gap magnitude of `2^-1074`.

| Input | Expected spacing |
| --- | --- |
| Either zero sign | `2^-1074` |
| `-2^-1074`, `2^-1074` | `-2^-1074`, `2^-1074` |
| `-1`, `1` | `-2^-52`, `2^-52` |
| `-2^52`, `2^52` | `-1`, `1` |
| Most negative finite, largest positive finite | Negative infinity, positive infinity |

The trial constructs the least subnormal with
`leastStep is 0.0 numpy.nextafter 1.0`; its small multiples supply the
subnormal fixtures without decimal exponents outside Mojj's supported
range. Independent expected results use those signed steps or explicit
literals. They cover both zero signs, small subnormals, both sides of the
smallest-normal boundary,
powers of two, neighbors of one, the finite extrema and their inward
neighbors, a matrix, and empty shapes. Infinity and generated-NaN inputs
are checked only through `numpy.isnan`: their results are NaNs, but
their bits are outside the exact domain. Native spacing passes NaN
inputs through unchanged, whereas stepping and subtraction need not
preserve a NaN's sign, signaling state, or payload. Floating-point
exception flags, non-Float64 inputs, invalid storage, and native error
messages are outside this derivation. No new primitive or compiler
recipe is added.

```sh
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/spacing.mojj
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/spacing.mojj
```
