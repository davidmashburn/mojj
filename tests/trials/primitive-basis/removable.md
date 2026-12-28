# Fill a removable singularity by selecting an array item

[removable.mojj](removable.mojj) builds point-free phrases for normalized
sinc and relative exponential. Each scalar cell computes a candidate,
appends its special value, and gathers item zero or one with a Boolean
mask. `rank 0` restores the input's dimensions, including empty matrices.
The unselected candidate can contain `0 / 0`; selection does not prevent
its evaluation, so floating-point exception flags are outside this check.

```text
rawSinc is (numpy.sin divide right) of circle
sinc is ((equal bind 0.0) gather (rawSinc append 1.0:)) rank 0
```

Monadic `circle` multiplies by the same rounded binary64 pi used by the
[native sinc kernel](../../../src/mojj/numpy_unary.mojo). The ordinary
candidate is `sin(pi*x) / (pi*x)`. Either sign of zero selects positive
one. Comparing against zero is exact under Mojj's relative tolerance.
The finite Float64 fixtures include both zero signs, least subnormals,
neighbors of one, a matrix, and empty matrices in both axis orders.
NaN payloads and sinc's explicit infinity handling are outside this
derivation's claimed agreement.

There is a second step one might try here. The [circle selector](circle-words.md)
for sine accepts only bounded arguments, whereas this phrase sends
the rounded product `pi*x` to the platform sine function. For example,
`x = 1e9` is finite but its product already exceeds the selector limit.
Even inside that limit the two sine implementations need separate bit
checks. Keep `numpy.sin` as a dependency of this construction.

```text
ratio is numpy.expm1 divide right
tiny is (less bind 0.0) of (minus bind 2.220446049250313e_16) of numpy.absolute
huge is (greater bind 0.0) of (minus bind 709.782712893384)
saturated is (huge gather (ratio append (1.0: divide 0.0:))) rank 0
exprel is (tiny gather (saturated append 1.0:)) rank 0
```

The [native relative exponential](../../../src/mojj/scipy_special.mojo)
returns one for `abs(x) < 2^-52`, infinity for
`x > 709.782712893384`, and `expm1(x) / x` otherwise. `expm1` retains the
small exponential increment that `exp(x) - 1` can lose. The two masks
preserve the native strict boundaries: they subtract the cutoff first,
then compare the residual against zero. A direct tolerant comparison
against either nonzero cutoff would merge its neighboring binary64 values.

`nearUnity` contains the immediate neighbors on both sides of `+2^-52`
and `-2^-52`, plus both zero signs. `nearOverflow` contains the overflow
cutoff and its immediate predecessor and successor. Separate Boolean
witnesses check both masks; native comparisons check the values, scalars,
matrices and empty matrices. Exprel also checks both infinities. These
comparisons claim Float64 agreement for non-NaN inputs; NaN payload
preservation and other dtypes remain open. No native primitive or compiler
recipe is added.

```sh
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/removable.mojj
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/removable.mojj
```
