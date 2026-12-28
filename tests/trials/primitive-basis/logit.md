# Log odds with a centered middle interval

[logit.mojj](logit.mojj) reconstructs `scipy.special.logit` from arithmetic,
`numpy.log`, `numpy.log1p`, comparisons and scalar selection. The trial
targets Float64 scalars and arrays. It preserves the branch arithmetic of
the [native kernel](../../../src/mojj/scipy_special.mojo), rather than
claiming correctly rounded log odds or portable bitwise agreement with an
external SciPy installation.

```text
belowCentral is (less bind 0.0) of (minus bind 0.3)
aboveCentral is (greater bind 0.0) of (minus bind 0.65)
outsideCentral is belowCentral or aboveCentral
odds is right divide (1.0: minus right)
centered is (times bind 2.0) of (minus bind 0.5)
centralLogit is (numpy.log1p minus (numpy.log1p of numpy.negative)) of centered
logit is (outsideCentral gather (centralLogit append (numpy.log of odds))) rank 0
```

Read the last line as: for each scalar, gather the central answer or the
ordinary log odds according to whether the input is outside the central
interval. `rank 0` puts those answers back into the input shape, including
empty axes. The target word is only a comparison, never a leaf of the
reconstruction.

The ordinary formula is `log(x / (1 - x))`. Near one half, its quotient
can round away a small displacement. For `0.3 <= x <= 0.65`, first form
`s = 2 * (x - 0.5)`, then use `log1p(s) - log1p(-s)`. These are the same
operations, in the same order, as the native central branch. At exactly
one half, the subtraction gives positive zero; subtracting `log1p(-0)`
from `log1p(+0)` also gives positive zero. No approximate midpoint test is
needed.

Both interval comparisons subtract their cutoff before comparing with
zero. Mojj's comparisons use relative tolerance; comparing directly with
`0.3` or `0.65` would absorb nearby inputs into the cutoff. The residual
comparison preserves the strict inequalities. Separate Boolean witnesses
check the predecessor, cutoff and successor on each side. The cutoff
itself uses the central formula.

The finite value comparisons cover those six cutoff inputs, the three
neighbors around one half, both signed zeros, one, the least two positive
subnormals, tiny and ordinary probabilities, and the predecessor of one.
Matrix, rank-three and empty-array cases check shape and Float64 dtype.
The exact runner compares every Float64 bit for these non-NaN results;
the reference runner separately compares optimized and unoptimized
evaluation. These are sampled checks, not a proof over all binary64 inputs.

Outside `[0, 1]`, the quotient's logarithm produces NaN. Both infinities
and an input NaN also produce NaN. Those blocks compare `numpy.isnan`
results, so they assert classification only. NaN sign, payload, signaling
behavior, floating-point exception flags, errno, other dtypes and error
diagnostics are outside this trial's agreement claim. Both candidates
are evaluated before selection; an unselected candidate can contain a
division by zero or an invalid logarithm. No new primitive, optimizer
recipe or performance claim is introduced.

```sh
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/logit.mojj
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/logit.mojj
```
