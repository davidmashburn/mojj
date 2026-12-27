# Reading Float64 fields with ordinary words

The [trial](float-fields.mojj) starts with two Float64 operations, division
and copying a sign. It uses them to express reciprocal, absolute value and
seven Boolean tests. It then uses the flags to recover sign and angle.
To detect a negative sign bit, copy each sign onto one and compare
the result with zero.

```mojj
signedOne is 1.0 bind numpy.copysign
negativeBit is (less bind 0.0) of signedOne
```

A direct comparison with zero would miss negative zero and negative NaNs.
The two possible signed ones compare exactly. Binding positive one on
the other side of `numpy.copysign` clears the sign instead, giving the
magnitude.

```mojj
inverse is 1.0 bind numpy.divide
infinity is inverse of 0.0:
magnitude is numpy.copysign bind 1.0
unordered is unequal reflex
infinite is magnitude equal infinity
finite is infinite nor unordered
```

Every non-NaN equals itself, including infinities. The comparison with
positive infinity only accepts infinity, since Mojj excludes unequal
infinite operands from its relative tolerance. For comparison with zero
the smaller magnitude is zero, so the strict relative test cannot admit
a nonzero value, even a subnormal. That makes `equal bind 0.0` the
logical negation of a Float64 atom. Combining the infinity flag with the
sign or its negation separates the two infinities.

For `numpy.sign`, return the signed one unless the input is zero or NaN.
Selecting the input itself in those two cases preserves its sign.
For the angle of a real number, `circle` multiplies the sign bit by π.
That gives π even for negative zero. A NaN passes through unchanged.

```mojj
keepSignValue is zero or unordered
signValue is (keepSignValue gather (signedOne append right)) rank 0
phase is circle of negativeBit
angleValue is (unordered gather (phase append right)) rank 0
imaginary is shape reshape 0.0:
```

Each `gather` here chooses between two scalar values. Applying it at
rank zero makes the selection separately for every atom. The imaginary
part only needs the input shape because all supported numbers are real.
This trial uses a Float64 zero to match the Float64 output.

The examples include both zero signs, subnormals formed by dividing
small normal numbers, infinities, generated NaNs, a matrix, scalars and
empty frames. Two examples also check self-inequality on Int64 and
zero comparison on Bool. Copying a sign and dividing require Float64.
The examples make no claim about arbitrary NaN payload propagation in
arithmetic, exception flags, invalid storage or resource exhaustion.

[The S and K trial](constructive/README.md) takes a different route to
the same seven flags. It also builds absolute value, negation, sign
and imaginary part from the fraction, exponent and sign bits. [The Lean proof](../lean-rewrite-checks/FloatPredicates.lean)
connects those list formulas to binary64 masks for every bit pattern.
That proof covers neither the floating-point phrases above nor the
implementation of the evaluator.

```sh
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/float-fields.mojj
pixi run test-primitive-basis-grouped tests/trials/primitive-basis/float-fields.mojj
```
