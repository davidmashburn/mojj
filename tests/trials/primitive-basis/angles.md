# Angle units by one multiplication

[The trial](angles.mojj) replaces the monadic Float64 words
`numpy.deg2rad` and `numpy.rad2deg` with two bound multiplications.

```text
radians is times bind 0.017453292519943295
degrees is times bind 57.29577951308232
```

Read each as “multiply the input by the conversion factor.” These are the
exact decimal constants and the `x * constant` order used by
[`_Deg2Rad` and `_Rad2Deg`](../../../src/mojj/numpy_unary.mojo).
Computing `x * pi / 180`, `x / 180 * pi`, or their inverses introduces
different intermediate rounding and overflow, so those formulas are not
the replacements tested here.

The domain is real Float64 scalars and arrays of any shape. The examples
cover both signs, both zeros, conventional angles, minimum subnormals,
underflow to signed zero, values around the normal/subnormal boundary,
the largest finite value, adjacent inputs at the radians-to-degrees
overflow boundary, infinities, matrices, a rank-three array and empty axes. The
smallest positive subnormal is constructed by `0.0 numpy.nextafter 1.0`.
NaNs are checked by classification. Their payloads and floating-point
exception flags are outside the comparison. Int64, Boolean, complex,
dyadic calls and invalid-input diagnostics are outside this trial. The
bound arithmetic and native unary wrappers need not accept the same
inputs there.

The [recipe matcher](../../../src/mojj/_recipes.mojo) compares the parsed
Float64 bits of the bound factor. An equivalent exponent spelling matches.
A neighboring Float64 value or a binding on the other side does not.
Only Float64 arguments take the native path. The written multiplication
still determines promotions for Bool and Int64 and diagnostics for
unsupported calls. [Native recipe tests](../../test_recipes.mojo) also
compare NaN payloads bit for bit on the tested toolchain.

```sh
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/angles.mojj
```

`--exact` compares dtype, dimensions and every Float64 bit pattern inside
each `source` block, including signed zeros and infinities. `--reference`
also compares each displayed result and noun assignment with its
unoptimized evaluation. In the NaN blocks the compared results are
Boolean masks. This is a source-order construction with bounded examples,
not a claim about other NumPy implementations or a performance result.
