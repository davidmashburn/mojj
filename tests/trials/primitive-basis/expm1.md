# Exponential minus one on small intervals

[expm1.mojj](expm1.mojj) constructs a bounded replacement for
`numpy.expm1` with the quadratic Taylor polynomial:

```mojj
halfSquare is (0.5 bind times) of square
quadratic is right plus halfSquare
smallExpm1 is quadratic numpy.copysign right
```

Read it as “input plus half its square, with the input's sign.” The sign
copy preserves negative zero after `-0 + 0` produces positive zero. The
construction retains multiplication, addition and sign copying as leaves.
Its coefficients describe the polynomial; there is no numerical answer
table or call through another exponential-family word.

## A domain with a rounding margin

Inputs have Float64 storage and satisfy either of these conditions:

- `|y| <= 2^-54`, including both zero signs and all subnormals.
- `1.25 * 2^-28 <= |y| <= 1.75 * 2^-28`, with the rounding margin below.

On the first domain, both `expm1(y)` and the evaluated polynomial round to
`y`. The second domain retains a correction of 13,107,200 through
25,690,112 output ulps. It consists of intervals inside a binade, rather
than a prescribed set of isolated input values.

One ulp throughout the second domain is `u = 2^-80`; the result stays in
the same binade as the input. Measure the computed quadratic correction
in those ulps:

```mojj
correctionUnits is (8388608.0 bind times) of square of (268435456.0 bind times)
fraction is right minus floor
clearRounding is (greater_equal bind 0.125) of numpy.absolute of ((fraction of correctionUnits) minus 0.5:)
```

The two scale factors are `2^23` and `2^28`, so `correctionUnits` computes
`c = round(y*y / (2*u))`. Multiplications by the powers of two are exact
here. `clearRounding` requires `|frac(c) - 1/2| >= 1/8`: the computed
correction must stay at least one eighth of an ulp away from an addition
midpoint. `inDomain` records both the magnitude and margin conditions;
the formula itself does not reject inputs outside them.

For real `y` in the second magnitude interval, Taylor's bound gives

```text
|exp(y) - 1 - y - y*y/2| / u
    <= exp(|y|) * |y|^3 / (6*u)
    <= exp(7 * 2^-30) * 343/6144
    < 0.056.
```

The rounded product contributes at most `2^-29` output ulps. Together
these errors are below `1/16` ulp, which is smaller than the required
`1/8`-ulp margin. Consequently, under ordinary round-to-nearest binary64
evaluation, the final addition rounds to the mathematical `expm1` result
throughout this domain. This is a rounding argument for the polynomial;
agreement with a particular native math kernel is established by the
checked samples, rather than a proof that the kernel is universally
correctly rounded.

The margin matters. At `y = 4.6575223677791655e-9`, the quadratic correction
is exactly `13112320.5` ulps. Ties-to-even rounds the polynomial down,
while the positive cubic remainder puts the true result above the
midpoint. The trial compares the polynomial to its expected rounded
value, then subtracts it from the correctly rounded mathematical result
(`4.657522378625423e-9`). Testing this difference against zero exposes
the one-ulp disagreement despite Mojj’s relative comparison tolerance.
The magnitude bound also matters: the quadratic is not a replacement at
ordinary-sized inputs.

## Why subtracting one is insufficient

At `y = 1.25 * 2^-28`, `exp(y) - 1` loses the entire quadratic correction.
The constructive result and native `expm1` agree and differ from that
subtraction. This witness checks the numerical problem the quadratic
solves without using `exp` in the construction.

## Checks and limits

The affine test grid contains 257 input candidates across the second
magnitude interval. Its margin predicate retains 193 positive points;
both signs are checked. Other blocks cover the interval endpoints,
scalars, Float64 matrices and rank-three arrays, both zero signs, minimum
subnormals, the normal/subnormal boundary, and empty leading and interior
axes. Every `source` block has matching displays, including the Boolean
counterexample blocks.

Python exploration compared all 386 signed retained grid points with a
140-digit Decimal exponential, with no bit differences. A seeded sample
of 100,000 positive inputs retained 74,813 points through the same margin
test; both signs, 149,626 comparisons, agreed with Python `math.expm1`.
Among the excluded positive inputs, 3,675 disagreed with the quadratic.
Those observations support the domain choice and do not replace the
rounding bound or native Mojo verification.

```sh
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj --grouped tests/trials/primitive-basis/expm1.mojj
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/expm1.mojj
```

`--exact` checks dtype, full shape and Float64 bits, including zero signs;
`--reference` repeats comparisons with optimization disabled. These
commands are the native acceptance checks. No general `expm1`
elimination, other-dtype acceptance, infinity or NaN behavior,
floating-point exception-flag, or performance claim follows from this
bounded trial.
