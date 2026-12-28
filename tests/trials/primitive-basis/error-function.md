# Recover signed error-function values from the complement

[The trial](error-function.mojj) takes the complement at the magnitude,
then restores the input's sign.

```mojj
magnitude is (1.0: minus scipy.special.erfc) of numpy.absolute
errorFunction is magnitude numpy.copysign right
```

The mathematical identity is `erf(x) = copysign(1 - erfc(abs(x)), x)`.
The Float64 agreement claimed here is deliberately finite: the seven
magnitudes `k/8`, for integers `12 <= k <= 18`, with either sign. These
span `[1.5, 2.25]` and give seven distinct, nonsaturated magnitudes. The
claim does not cover every Float64 input between the grid points. Signed
zeros and infinities are separate exact cases.

## A margin for the subtraction

All seven exact positive answers lie in `[0.5, 1)`, whose Float64 spacing
is `U = 2^-53`. Independent rational enclosures give these lower bounds
on the distance from each answer to its nearest rounding midpoint.

| Input magnitude | Midpoint distance, in units of `U` |
| --- | ---: |
| 1.5 | > 0.194952 |
| 1.625 | > 0.346620 |
| 1.75 | > 0.306964 |
| 1.875 | > 0.228642 |
| 2.0 | > 0.301193 |
| 2.125 | > 0.441015 |
| 2.25 | > 0.257198 |

The exact complements are positive and below `1/16`. Their Float64
spacing is at most `2^-57 = U/16`. Thus an `erfc` error of at most two of
its own ulps perturbs the exact subtraction by at most `U/8`, less than
every margin above. Correctly rounding that subtraction gives the
independently rounded error function. Copying its sign is exact.

The enclosures use the alternating series
`erf(x) = (2/sqrt(pi)) * sum((-1)^n*x^(2n+1)/(n!*(2n+1)))`.
The sum through `n = 159` is a lower bound; adding the next term is an
upper bound. Terms decrease from well before that truncation for this
grid. Machin's identity, `pi = 16*atan(1/5) - 4*atan(1/239)`, with 100
and 32 alternating terms respectively, bounds pi using rational numbers.
Integer square roots at scale `10^110` bound its square root. These
bounds determine a unique rounded Float64 value for every fixture,
independently of either native special function.

[The standalone certificate](error-function.py) reproduces these bounds
using only Python's standard library. It reads both signed fixture vectors
from the trial and the margin table above, rejecting changed grids,
incorrect fixtures and stale six-place margins. Its true-value bounds
use rational arithmetic and integer square roots; neither `erf` nor
`erfc` supplies an oracle. The libm accuracy check remains separate.

On the checked Darwin system libm, Python's `math.erfc` is within two
ulps at every grid point; the largest observed error is below 1.553 ulps.
Both the construction and `math.erf` match every independently rounded
fixture, with both signs. This measures the leaf accuracy needed by the
argument; it is not a promise about every libm. The Mojj trial compares
its own [native wrappers](../../../src/mojj/scipy_special.mojo) and pins
those same independent values. A different library can fail that check.

## Sign, shape and the cancellation boundary

At either signed zero, `erfc(abs(x))` is one, so subtraction gives
positive zero and `copysign` restores the original sign. At infinity,
the positive `erfc` tail is zero and the result is the corresponding
signed one. The trial also checks a scalar, a matrix and an empty rank
three array. The exact runner checks Float64 bits, shape and dtype.

The last two blocks give a structural near miss: the least positive
Float64 subnormal and its negative. Their complementary error function
rounds to one, so the construction returns signed zeros. Their correctly
rounded error function is the input itself. This is cancellation, not a
borderline one-ulp disagreement between library approximations.

General inputs, NaN payloads, other dtypes and diagnostics are outside
this trial. No replacement of either primitive or performance claim is
made.

```sh
python3 -B tests/trials/primitive-basis/error-function.py
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/error-function.mojj
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/error-function.mojj
```
