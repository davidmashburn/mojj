# Entropy as logarithms and explicit choices

[entropy.mojj](entropy.mojj) builds the Float64 forms of
`scipy.special.entr` and `scipy.special.rel_entr` from logarithms,
arithmetic and selection. The relative-entropy derivation has a callable
positive-input phrase and a separate domain-selection stage. Keeping the
stages separate fits Mojj's 64-node expression limit.

```text
positiveEntropy is (greater bind 0.0) gather (__: append (minus times numpy.log))
zeroEntropy is (equal bind 0.0) gather (positiveEntropy append 0.0:)
entr is (numpy.isnan gather (zeroEntropy append right)) rank 0
```

Read `minus times numpy.log` as “multiply the negated input by its
logarithm.” This preserves the [native kernel's](../../../src/mojj/scipy_entropy.mojo)
operation order, including negative zero at one. Negative inputs select
negative infinity, both signs of zero select positive zero, and NaNs
select the original input. `rank 0` makes these choices per atom and
restores the input frame, including empty frames.

Relative entropy needs three numerical formulas:

```text
nearRatio is ((greater bind 0.0) of (minus bind 0.5)) and ((less bind 0.0) of (minus bind 2.0))
normalRatio is ((greater_equal bind 0.0) of (minus bind 2.2250738585072014e_308)) and numpy.isfinite
ratioKind is normalRatio plus nearRatio
logDifference is (numpy.log of left) minus (numpy.log of right)
logChoices is logDifference append (numpy.log of divide) append (numpy.log1p of (minus divide right))
positiveRelEntr is (left times ((ratioKind of divide) gather logChoices)) rank 0
```

For positive `x` and `y`, `ratioKind` indexes these logarithmic choices:

| Index | Ratio `r = x / y` | Selected logarithm |
| --- | --- | --- |
| 0 | Subnormal, zero, infinite or NaN | `log(x) - log(y)` |
| 1 | Finite normal ratio outside the open interval `(0.5, 2)` | `log(r)` |
| 2 | `0.5 < r < 2` | `log1p((x - y) / y)` |

The final multiplication keeps `x` on the left, as the native kernel
does. Near equal operands, subtracting before dividing retains a small
relative difference that division could round away. At the other
extreme, the log difference avoids relying on an overflowed or poorly
resolved subnormal ratio. Positive infinities are included: two
infinities reach the log-difference formula and produce NaN.

Mojj's ordinary Float64 comparisons use relative tolerance. Subtract
each finite boundary before comparing with zero, so adjacent Float64
values choose the native branch exactly. In particular, the comparisons
at `0.5` and `2` are strict, while the minimum-normal boundary is
inclusive. Separate mask blocks test both neighbors and the boundary;
matching final values alone can conceal a wrong branch.

The remaining stages encode the extended-real domain:

```text
positivePair is ((greater bind 0.0) of left) and ((greater bind 0.0) of right)
zeroPair is ((equal bind 0.0) of left) and ((greater_equal bind 0.0) of right)
nanPair is (numpy.isnan of left) or (numpy.isnan of right)
domainKind is (nanPair gather ((positivePair plus (double of zeroPair)) append 3:)) rank 0
guardRelative is (left gather (_: append right append 0.0: append (abs of (0.0: divide 0.0:)))) rank 0
```

`domainKind` is an Int64 selector: zero for invalid inputs, one for two
positive inputs, two for zero `x` with nonnegative `y`, and three for a
NaN in either input. The NaN choice takes precedence. `guardRelative`
selects from `[+infinity, computed result, +0.0, canonical NaN]`.
The complete cases bind the provisional result and selector separately:

```text
source is domainDenominators
parts is domainNumerators positiveRelEntr source
kinds is domainNumerators domainKind source
kinds guardRelative parts
domainNumerators scipy.special.rel_entr source
```

The trial covers Float64 scalars, scalar extension on either side,
equal-shaped matrices, and empty matrix and rank-three frames. Distinct
numerator and denominator vectors exercise the dyadic wiring. Fixtures
include signed zeros, generated quiet NaNs of both signs, infinities,
the smallest subnormal, and division overflow and underflow. Entr's
explicit scalar expectations distinguish its negative zero at one from
the positive zero returned for either zero input.

```sh
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/entropy.mojj
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/entropy.mojj
```

The exact check compares dimensions, dtype and every Float64 bit; the
reference check also compares optimized and unoptimized evaluation.
Display agreement alone does not establish signed-zero or NaN-bit
agreement. General trailing-axis broadcasting, other dtypes, malformed
storage, arbitrary NaN payloads and signaling NaNs are outside these
fixtures. Native diagnostics, allocation limits and floating-point
status flags are unverified. Unused candidates are evaluated eagerly,
so selecting a valid result does not reproduce the native branch's
floating-point exception behavior.
