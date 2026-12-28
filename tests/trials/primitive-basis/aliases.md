# Shared real kernels under two public names

[The trial](aliases.mojj) checks three pairs of public Float64 words.

| Trial spelling | Compared public word | Shared scalar kernel |
| --- | --- | --- |
| `scipyCbrt is numpy.cbrt` | `scipy.special.cbrt` | `_Libm["cbrt"]` |
| `scipyLog1p is numpy.log1p` | `scipy.special.log1p` | `Log1p`, which calls C `log1p` |
| `numpyI0 is scipy.special.i0` | `numpy.i0` | `I0` |

These are shared-kernel aliases in Mojj. Each row retains one of the
same-function public words as a leaf. It therefore establishes no
primitive-basis reduction and makes no circular derivation claim.

The evidence is in the
[`numpy_unary` registrations](../../../src/mojj/numpy_unary.mojo) and
[`scipy_special` registrations](../../../src/mojj/scipy_special.mojo).
Both names in each pair instantiate the same
[`_UnaryWord` Float64 mapping wrapper](../../../src/mojj/_unary_word.mojo)
with the kernel shown above. That wrapper preserves noun shape and uses
the same validation path. The scalar implementations live in
[`scientific`](../../../src/mojj/scientific.mojo) and
[`_i0`](../../../src/mojj/_i0.mojo). This source sharing is stronger evidence
for these Mojj aliases than agreement on a finite sample. It says nothing
about independent NumPy and SciPy releases or external-library accuracy.

The executable comparisons cover real Float64 scalars and arrays, both
signs and zeros, minimum subnormals, extreme finite values, infinities,
NaNs, matrices, a rank-three array and empty axes. Cube-root examples span
negative and positive inputs. The logarithm includes tiny increments,
`-1`, its neighbors and out-of-domain values. I0 includes both sides of
its magnitude-eight kernel boundary and the exponential overflow region.
Its current kernel returns NaN for infinite input. The smallest positive
subnormal is constructed by `0.0 numpy.nextafter 1.0`.

```sh
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/aliases.mojj
```

`--exact` compares dtype, dimensions and Float64 bits in each `source`
block, including zero signs, finite results and infinities. NaN cases
compare Boolean classification masks to avoid a NaN-payload claim.
`--reference` compares displays and noun assignments with unoptimized
evaluation. Other dtypes, complex inputs, dyadic calls, invalid-input
diagnostics and floating-point exception flags are not exercised here.
No optimizer recipe or performance improvement is claimed.
