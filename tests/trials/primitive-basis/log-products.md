# Logarithmic products with a zero factor

[log-products.mojj](log-products.mojj) expresses the two Float64 products
using a logarithm, multiplication and selection.

```text
zeroFactor is ((equal bind 0.0) of left) and (numpy.logical_not of numpy.isnan of right)
xlogy is (zeroFactor gather ((left times (numpy.log of right)) append 0.0:)) rank 0
xlog1py is (zeroFactor gather ((left times (numpy.log1p of right)) append 0.0:)) rank 0
```

Read the first definition as “the factor is zero and the logarithm's
argument is not NaN.” The two choices are `[x * log(y), +0.0]`.
The flag selects the product normally and positive zero for that special
case. This includes a negative zero factor and arguments outside the
logarithm's real domain. A NaN argument still produces NaN when the
factor is zero. Multiplying the product by a mask would retain its NaN
instead of selecting zero.

`xlog1py` changes only the logarithm to `log1p(y)`. Computing `log(1 + y)`
would lose small increments such as `1e-16` when the addition rounds to
one. In both definitions, `rank 0` makes the two choices separately for
each pair of atoms and reassembles the frame, including empty frames.

The [native kernels](../../../src/mojj/scipy_entropy.mojo) have the same
zero rule and use the same underlying logarithms. Keeping the factor on
the left of multiplication also retains their operand order: reversing
the operands can change which NaN supplies its sign or payload when both
are NaN. Selecting the literal `0.0` gives positive zero; other zero
results keep the product's sign. For example, `xlogy(-1, 1)` and
`xlog1py(1, -0)` both give negative zero.

The trial covers Float64 scalars, scalar extension on either side,
equal-shaped matrices and empty frames. Its fixtures include both zero
signs, subnormals, overflow, underflow, generated NaNs of both signs,
infinities and values on either side of the domain boundaries at zero
and minus one. General trailing-axis broadcasting and other dtypes are
outside this derivation's scope. The display check cannot establish NaN
payload agreement; the exact compiled check compares the bits of the
generated fixtures. Arbitrary payloads and signaling NaNs need native
fixtures. The phrase evaluates the product before selecting, so it does
not reproduce the native branch's floating-point exception behavior.

```sh
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/log-products.mojj
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/log-products.mojj
```
