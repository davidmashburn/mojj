# Round finite Float64 values by their remainders

The [trial](rounding.mojj) replaces `numpy.floor`, `numpy.ceil`,
`numpy.trunc` and `numpy.rint` using arithmetic, comparisons,
`numpy.absolute`, `numpy.fmod` and `numpy.copysign`. None of the four
rounding words occurs in a replacement's expanded leaves.

The implementation uses distinct leaves.
[`numpy_arrays.mojo`](../../../src/mojj/numpy_arrays.mojo) calls libm's
`fmod` and `copysign` directly. [`numpy_unary.mojo`](../../../src/mojj/numpy_unary.mojo)
uses separate libm `floor`, `ceil` and `trunc` calls, and the LLVM
`roundeven` intrinsic for `rint`. The construction assumes the ordinary
finite binary64 contract of those leaves. It does not establish that
remainder is a minimal primitive or prove libm's internal algorithm.

## Remove the fraction, then adjust its direction

`fmod(x, 1)` has the sign of `x` and magnitude below one. Subtracting it
leaves the integer toward zero. A negative nonzero fraction needs one
further step down for floor. A positive nonzero fraction needs one step
up for ceil.

```mojj
fraction is numpy.fmod bind 1.0
whole is right minus fraction
negativeFraction is (less bind 0.0) of fraction
positiveFraction is (greater bind 0.0) of fraction
truncByRemainder is whole numpy.copysign right
floorByRemainder is (whole minus (1.0: times negativeFraction)) numpy.copysign right
ceilByRemainder is (whole plus (1.0: times positiveFraction)) numpy.copysign right
```

Multiplying each Boolean by `1.0` keeps the arithmetic Float64. The
final sign copy matters because subtracting a negative zero remainder from a
negative zero input can produce positive zero. All three mathematical
answers have the input's sign, so copying it also preserves negative
zero when a negative fraction rounds to zero.

## Choose the nearest member of an even pair

For a nonnegative input, subtract the remainder modulo two. The result
is an even integer, and its remainder lies in `[0, 2)`. Add zero through
`0.5`, one above `0.5` and below `1.5`, or two from `1.5` onwards. Thus
both exact halfway cases choose the even endpoint. Finally copy the
original input's sign.

```mojj
pairRemainder is numpy.fmod bind 2.0
aboveHalf is (greater bind 0.0) of (minus bind 0.5) of pairRemainder
atLeastThreeHalves is (greater_equal bind 0.0) of (minus bind 1.5) of pairRemainder
nearestEvenMagnitude is (right minus pairRemainder) plus (1.0: times (aboveHalf plus atLeastThreeHalves))
rintByRemainder is (nearestEvenMagnitude of numpy.absolute) numpy.copysign right
```

The subtraction before each comparison is deliberate. Mojj's Float64
comparisons include a relative tolerance. Directly comparing with
`0.5` or `1.5` would blur adjacent representable values. Comparison with
zero distinguishes every nonzero shifted difference. The differences
cannot underflow at these boundaries. This also avoids adding `0.5` to
the input, which would lose information near large integral values.

## Domain and checks

The intended domain is every finite Float64 noun with valid storage,
including both zero signs, subnormals and empty axes. The constructions
preserve shape and return Float64. They do not convert to an integer
dtype, so the finite range is not limited by Int64. Beyond the
fractional precision limit the remainders already encode the available
integer parity. At magnitudes of at least `2^53`, every representable
value is even and the modulo-two remainder is zero.

The fixtures cover ordinary fractions, positive and negative halfway
ties of both parities, immediate `nextafter` neighbors of half-integers
and integers, the smallest subnormal, the normal/subnormal boundary,
the `2^51`, `2^52` and `2^53` precision boundaries, and both largest
finite values. They include scalar zero signs, vectors, a matrix, a
cube, and empty leading and internal axes. The ordinary vector and
scalar zeros have explicit Float64 expected values as third displays.

```sh
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/rounding.mojj
```

`--exact` checks dtype, complete shape and every Float64 bit pattern
within each source block, including zero signs. `--reference` compares
each display and noun assignment with optimization disabled. Printed
decimal agreement alone is insufficient for these checks.

Infinities, NaNs and their payloads are outside this trial. Subtraction
of an infinite input and its NaN remainder does not reproduce the
native rounding result. Bool and Int64 inputs are also excluded because
the chosen remainder and sign-copy leaves require Float64, while the
native rounding words have their own dtype rules. There is no claim
about exception flags, alternate rounding environments, malformed
storage, resource limits or performance. The fixtures cover a finite sample of binary64 inputs.
