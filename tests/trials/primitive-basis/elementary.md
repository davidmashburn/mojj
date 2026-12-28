# Elementary functions through existing words

[The trial](elementary.mojj) expresses three native NumPy words with the
existing language words for the same functions:

```mojj
squareRoot is sqrt
naturalLog is logarithm
realPower is power
twoTo is 2.0 bind power
```

`squareRoot` and `naturalLog` take one input. `realPower` takes the base
on the left and the exponent on the right. `twoTo` fixes the base, leaving
the exponent open. These phrases introduce no arithmetic primitive, but
they retain square root, logarithm and power as leaves; they do not derive
those operations from a smaller basis.

| Native word | Language phrase | Domain exercised |
| --- | --- | --- |
| `numpy.sqrt` | `sqrt` | Nonnegative Float64 values, both zero signs, positive infinity; NaN classification |
| `numpy.log` | `logarithm` | Nonnegative Float64 values, both zero signs, positive infinity; NaN classification |
| `numpy.power` | Dyadic `power` | Float64 operands with finite exponents; nonnegative bases except negative zero, or finite negative bases with integral exponents; NaN classification |
| `numpy.exp2` | `2.0 bind power` | Float64 integer exponents from `-10` through `10` |

The first three are direct function correspondences with restricted input
contracts. The last is a deliberately small exact-power construction.

## Kernels and numerical boundaries

[`Root` in `verbs.mojo`](../../../src/mojj/verbs.mojo) and
[`Sqrt` in `core.mojo`](../../../src/mojj/core.mojo) both call
`std.math.sqrt`. The
[`numpy.sqrt` registration](../../../src/mojj/numpy_unary.mojo) wraps
`Sqrt`. This shares the scalar square-root operation, rather than giving
an independent algorithm. The language word checks for a negative value
and raises an error; the native wrapper passes it to the scalar kernel.
Negative inputs are therefore outside this replacement. Both zero signs
are accepted and preserved.

[`Logarithm` in `real_verbs.mojo`](../../../src/mojj/real_verbs.mojo)
checks for a negative input, then uses LLVM's `llvm.log.f64` intrinsic.
The native `numpy.log` registration uses
[`_Libm["log"]`](../../../src/mojj/scientific.mojo), an external libm
call. Zero of either sign produces negative infinity, and one produces
positive zero. Negative inputs have different error behavior. The two
routes express the same function on the shared domain, but their source
does not prove independent algorithms or universal bitwise agreement
across compiler targets and math libraries.

`Power` and `_real_power` in
[`real_verbs.mojo`](../../../src/mojj/real_verbs.mojo) use LLVM's
`llvm.pow.f64` intrinsic. The
[`numpy.power` kernel](../../../src/mojj/numpy_arrays.mojo) uses an
external `pow` call, with explicit identities for a base of one or an
exponent of zero. This also is a correspondence between scalar math
routes, not an independent derivation of power. The examples include
finite positive fractional powers, finite negative bases with odd
integral exponents, zero exponents, and base-two underflow and overflow.

The operand dtypes matter. With a Float64 exponent, language `power`
normalizes a zero base to positive zero. Consequently `_0.0 power 3.0`
and `_0.0 numpy.power 3.0` have different zero signs. Negative-zero bases
are excluded. A finite negative base with a nonintegral exponent, or a
negative base with an infinite exponent, raises in language `power`;
the native kernel passes the pair to libm. Integer and Boolean exponents
also have special language rules, including a Boolean exponent that
preserves the base's dtype, whereas native `numpy.power` requires
Float64 operands. The literals in this trial use decimal points to keep
the numerical inputs and explicit expected results Float64; a vector
written using only integer `0` and `1` would infer Bool.

`numpy.exp2` uses the separate libm `exp2` symbol. Every tested exponent
from `-10` through `10` has an exactly representable, finite, normal
binary64 result, so the trial supplies all 21 Float64 expected values.
This bounded example does not justify replacing `exp2` for arbitrary
fractional exponents or near underflow and overflow.

## Shape and checks

All compared inputs have valid Float64 storage. The examples cover
scalars, vectors, matrices, rank-three arrays, empty leading and interior
axes, minimum subnormals, the normal/subnormal boundary, neighbors of
one, the largest finite input, and infinity where applicable. Power uses
equal-shaped operands or scalar extension. Language atomic agreement and
native trailing-axis broadcasting are different contracts, so other
broadcast patterns are outside this trial. The
[`_UnaryWord` wrapper](../../../src/mojj/_unary_word.mojo) requires
Float64 for these native unary functions, while the language words also
accept other numeric dtypes; those acceptance rules are not reproduced.

```sh
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj --grouped tests/trials/primitive-basis/elementary.mojj
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/elementary.mojj
```

Each `source` block contains matching displays. `--exact` checks dtype,
complete shape and Float64 bits, including signed zeros and infinities;
`--reference` also compares noun assignments and displays with optimization
disabled. NaNs are compared through Boolean classification masks, not
payloads. Explicit expected values check elementary identities and exact
powers rather than relying only on agreement between two math routes.
No exception-flag, diagnostic, malformed-storage, complex-number,
optimization or performance claim follows from these examples.

Both runs check 88 results across 35 blocks.
