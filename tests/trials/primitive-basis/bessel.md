# Unscale two Bessel functions

[bessel.mojj](bessel.mojj) builds monadic `numpy.i0`, `scipy.special.i0`,
and `scipy.special.i1` from the scaled Bessel words.

```text
growth is numpy.exp of numpy.absolute
i0FromScaled is growth times scipy.special.i0e
i1FromScaled is growth times scipy.special.i1e
```

Read each fork as “multiply exponential growth by the scaled Bessel
value.” The scaled functions remove `exp(abs(x))` from I0 and I1, so the
shared growth factor restores it. Keeping the exponential on the left
matches Mojj's native multiplication order.

## Exact agreement with the native words

The exact domain is well-formed, owned Float64 scalars and arrays whose
atoms are finite, with successful allocation and the same build and
floating-point environment. Shape and dtype are preserved, including
empty axes. The comparison uses Mojj's native approximations. It does
not establish correct rounding of the mathematical Bessel functions.

Both I0 spellings use the same [`I0` kernel](../../../src/mojj/_i0.mojo).
For nonzero finite inputs it calls the same `exp(abs(x))` and
[`I0e`](../../../src/mojj/_i0e.mojo) as the first fork, in the same order.
The [`I1` kernel](../../../src/mojj/_i1.mojo) likewise multiplies that
exponential by the same [`I1e`](../../../src/mojj/_i1e.mojo) as the second
fork. Thus each finite result has the same bits as its native counterpart,
including overflow results. No approximation to a scaled kernel is
introduced by these phrases.

The native unscaled words guard zero explicitly. Their scaled partners
return one for I0e and positive zero for I1e at either zero sign.
Since `exp(abs(±0))` is one, the forks reproduce I0's exact one and I1's
positive zero. Reciprocal checks distinguish positive zero from negative
zero in the runnable trial.

## Where the boundaries matter

The trial constructs the least subnormal with
`leastStep is 0.0 numpy.nextafter 1.0` and checks small signed multiples.
At these inputs the growth factor rounds to one. I1 therefore inherits
the scaled kernel's underflow behavior. In particular, input `leastStep`
returns `leastStep`, and input `3 * leastStep` returns `2 * leastStep`.
The corresponding negative inputs give negative results. These are the
current native results. The [I1e notes](../../scipy/i1e/README.md) describe
the scaled kernel's approximation error. An error relative to scaled I1e
does not imply the same error relative to unscaled I1. These checks record
the native behavior.

Neighbors formed with `numpy.nextafter` cover the smallest-normal
boundary, the scaled kernels' interval split at eight, and exponential
overflow. On the current platform, `709.782712893384` and its predecessor
have finite exponentials, while its successor overflows. At `710`, the
mathematical I0 and I1 are still finite but the exponential factor has
already overflowed. Both forks preserve the native early overflow to
positive infinity for I0 and signed infinity for I1. The examples also
cover the largest finite magnitudes, a matrix, and empty shapes.

At either input infinity the scaled results are signed or positive zero
and the growth factor is positive infinity. Their product is NaN, which
matches the native unscaled words' classification. Generated NaN inputs
also produce NaNs. These cases are compared only through `numpy.isnan`.
NaN bits, payloads, signaling state, exception flags, and errno are outside
the exact domain. Other dtypes, malformed storage, native rejection
messages, and allocation failures are also outside this derivation.
No new primitive or compiler recipe is added.

```sh
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/bessel.mojj
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/bessel.mojj
```
