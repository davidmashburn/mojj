# Log sigmoid and softplus without a large exponential

[Try the definitions](log-sigmoid.mojj) on Float64 scalars and arrays.
The examples include infinities, both signs of zero and an empty matrix.
They leave NaN payloads and other dtypes outside the comparison.

## Start with the shorter phrase

```text
addOneInLogSpace is numpy.logaddexp bind 0.0
```

`numpy.logaddexp` adds two quantities given their logarithms and returns
the logarithm of the result. Zero is the logarithm of one. Fixing the
second argument at zero therefore gives softplus, `log(exp(x) + 1)`.

## Share the smaller pieces

What if we only have an exponential and a logarithm that can handle a
small increment? These definitions give both functions.

```text
negativePart is numpy.minimum bind (negate 0.0)
correction is numpy.log1p of numpy.exp of numpy.negative of numpy.absolute
logSigmoid is negativePart minus correction
softplus is numpy.negative of logSigmoid of numpy.negative
```

The log of the sigmoid is `-log(1 + exp(-x))`. For negative inputs,
factoring out `exp(-x)` gives `x - log(1 + exp(x))`. In both cases the
exponential only needs a nonpositive argument, `-abs(x)`. The correction
is the same on either side of zero. Subtract it from the input on the
negative side and from negative zero on the positive side.

At `-1000`, computing the sigmoid first can give zero, which loses the
finite log sigmoid of `-1000`. At `40`, adding the tiny exponential to one
rounds to one. `log1p` keeps the small correction. At `1000` the correction
itself rounds to positive zero. Starting from negative zero then gives
the same negative zero as negating the correction directly.

The [Lean model](../lean-rewrite-checks/LogSigmoid.lean) checks both
branches for every non-NaN binary64 input. It assumes the shared math
calls return nonnegative finite results here and exact values survive
rounding. It also shows why positive zero fails.

To recover softplus, reflect the input and negate the log sigmoid.
The [native unary kernels](../../../src/mojj/scipy_special.mojo) use the
same reflection. The [two-argument kernel](../../../src/mojj/numpy_arrays.mojo)
takes a separate path at zero, using `log(2)` where the longer phrase
uses `log1p(1)`. Agreement here is a check of this math library on these
examples.

The named `scipy.special.log_expit` uses the shared correction in
reference mode. Writing `negate 0.0` constructs negative zero from an
existing constant. If any input is NaN, the name calls the native kernel.
Subtracting two NaNs in the raw phrase can choose a different sign or
payload from negating a single correction. The [status probe](predicate-status/log_expit.mojo)
checks both paths against the native word, including flags left by earlier
operations. On NaNs the probe compares each name with native code and
each written subtraction with its unoptimized tree.

For Float64 inputs without NaNs the compiler can recognize the entire
`negativePart minus correction` fork as `scipy.special.log_expit`.
The matcher checks the verb and exact literal inside `(negate 0.0)`.
If a NaN occurs anywhere, the written fork keeps its own subtraction.
The reflection of the named log sigmoid has a separate softplus recipe.
`numpy.logaddexp bind 0.0` has no such substitution.

```sh
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/log-sigmoid.mojj
```
