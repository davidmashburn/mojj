# Bearings from one arctangent and two sign choices

[quadrants.mojj](quadrants.mojj) constructs a dyadic `quadrants` phrase
with the argument order of `y numpy.arctan2 x`. It reduces the calculation
to division, circle's ordinary arctangent, a quadrant selection and sign
transfer. The result is computed from the coordinates; there is no table
of answers indexed by the test inputs.

```text
signedOne is 1.0 bind numpy.copysign
negativeBit is (less bind 0.0) of signedOne
zero is equal bind 0.0
bothZero is (zero of left) and (zero of right)
acute is (_3 bind circle) of ((abs of left) divide ((abs of right) plus bothZero))
unsignedAngle is ((signedOne of right) times acute) plus (3.141592653589793: times (negativeBit of right))
quadrants is unsignedAngle numpy.copysign left
```

Read the phrase as: find the acute angle from `abs(y) / abs(x)`; reflect
it around pi when the sign bit of `x` is set; copy the sign of `y` to the
result. Reflection uses `signedOne(x) * acute + pi * negativeBit(x)`:
this is `acute` on the right half plane and `pi - acute` on the left.
Every step acts elementwise, retaining Float64 output and array shape,
including empty axes. The acute-angle expression occurs only once.

`bothZero` adds one to the denominator only at the origin. The ratio there
is therefore zero rather than NaN; the two coordinate sign bits still
choose `+0`, `-0`, `+pi` or `-pi`. With a nonzero `y` and a zero `x`, the
ratio is infinity, whose arctangent is pi/2. A comparison `x < 0` would
lose the negative-zero half of this behavior, which is why `negativeBit`
first copies the sign to a nonzero one.

## Explicit bounded comparison domain

The trial uses real Float64 pairs satisfying at least one of these
conditions, with `abs(x) <= 2` and `abs(y) <= 2` throughout:

- A horizontal strip: `1 <= abs(x) <= 2` and `abs(y) <= 2^-60`.
- An axis: `x` or `y` is either signed zero.
- A diagonal: `abs(x) = abs(y)`.

This includes variable small bearings, every quadrant, both signed axes,
and every signed origin. The strip keeps the arctangent correction far
below Float64 rounding at the quotient and makes negative-x bearings
round to signed pi. The axes and diagonals supply the quarter- and
eighth-turn cases. The construction itself does not test membership in
this domain.

Fixtures cover strip endpoints and adjacent interior values, several
non-power-of-two denominators, both zero signs, the least subnormal,
division underflow to signed zero, diagonal scaling down to the least
subnormal, matrices, both scalar extension directions and empty arrays.
The expected values check origin signs and the four diagonal results
independently of the native word. The native
[`numpy_arctan2`](../../../src/mojj/numpy_arrays.mojo) calls platform
`atan2`; circle selector `_3` calls platform `atan` in
[`circle.mojo`](../../../src/mojj/circle.mojo).

## Why this does not replace general arctan2

The real-number identity can change the rounding of `atan2`. A separate
probe of the macOS arm64 math library gave these results:

| `(y, x)` outside the domain | Constructed result in hexadecimal | Native `atan2` result |
| --- | --- | --- |
| `(1, 2)` | `0x1.dac670561bb50p-2` | `0x1.dac670561bb4fp-2` |
| `(4, -1)` | `0x1.d0d6a1369bd33p+0` | `0x1.d0d6a1369bd34p+0` |

Both differ by one ulp. The first already fails in the positive-x half
plane; the second also exercises the reflection. These differences depend on the math library. Mojj’s relative
comparison would also treat these pairs as equal. To reproduce the
observation with the host library and inspect all the bits, run

```python
import math

for y, x in [(1.0, 2.0), (4.0, -1.0)]:
    acute = math.atan(abs(y) / abs(x))
    result = acute if x > 0 else math.pi - acute
    print(result.hex(), math.atan2(y, x).hex())
```

NaNs and pairs of infinite coordinates are also outside the domain:
their ratios can be NaN, which circle's arctangent rejects, while native
`atan2` has its own NaN and infinity behavior. Int64 and Boolean inputs,
NaN payloads, floating-point exception flags, diagnostics, unequal
non-scalar broadcasting frames and arbitrary finite bearings are outside
the comparison. No universal bitwise or performance claim follows from
the real-number formula.

```sh
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/quadrants.mojj
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/quadrants.mojj
```

The compiled command checks complete nouns and Float64 bits in each
`source` block and also
compares the unoptimized reference path. Passing these fixtures supplies
toolchain evidence; it is not an exhaustive check of every Float64 pair
inside the stated bounds.
