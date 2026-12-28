# Circular words from a selector

[circle-words.mojj](circle-words.mojj) supplies point-free phrases for the
twelve native `numpy.*` trig, hyperbolic and inverse words listed below.
The [inventory](inventory.md) already records `sin` and `cos` as syntax
expansions into circle selectors. These trials cover the separately named
native words; they add no new primitive and do not derive circle itself.

Fix the selector on the left and leave the input open on the right:

```text
sine is 1 bind circle
inverseHyperbolicTangent is _7 bind circle
```

The same phrase maps over Float64 scalars and arrays while preserving
their dimensions. Binding the selector replaces twelve names with one
operation and a small table of choices.

| Native word | Left selector | Input domain for the comparison |
| --- | ---: | --- |
| `numpy.sin` | `1` | Finite `abs(x) <= 596313653.72958016` |
| `numpy.cos` | `2` | Finite `abs(x) <= 596313653.72958016` |
| `numpy.tan` | `3` | Finite `abs(x) <= 596313653.72958016` |
| `numpy.sinh` | `5` | All non-NaN real Float64 values, including infinities |
| `numpy.cosh` | `6` | All non-NaN real Float64 values, including infinities |
| `numpy.tanh` | `7` | All non-NaN real Float64 values, including infinities |
| `numpy.arcsin` | `_1` | `-1 <= x <= 1` |
| `numpy.arccos` | `_2` | `-1 <= x <= 1` |
| `numpy.arctan` | `_3` | All non-NaN real Float64 values, including infinities |
| `numpy.asinh` | `_5` | All non-NaN real Float64 values, including infinities |
| `numpy.acosh` | `_6` | `1 <= x <= +infinity` |
| `numpy.atanh` | `_7` | `-1 <= x <= 1`, including infinite results at the endpoints |

The nine hyperbolic and inverse cases in
[circle.mojo](../../../src/mojj/circle.mojo) call the same platform libm
symbols as the corresponding
[native unary kernels](../../../src/mojj/numpy_unary.mojo), through
[`_Libm`](../../../src/mojj/scientific.mojo). In particular, retaining
`sinh` and `cosh` as shared kernels handles finite results at `710`, beyond
the point where `exp(x)` alone overflows. `asinh` and `acosh` accept the
largest finite input without constructing its square.

Sine, cosine and tangent take a different route: circle uses the LLVM
`sin`, `cos` and `tan` intrinsics, while the native words call libm.
They express the same real functions inside circle's magnitude limit;
universal bitwise agreement across compiler targets is not established.
The fixture comparisons can check the toolchain that actually runs them.

These are restricted-domain replacements. Circle raises an error outside
the table's inverse domains, for a NaN arctangent input, and for trig
inputs beyond its limit (including infinities and NaNs). The native unary
words pass those values to libm instead. The unchecked selectors `5`,
`6`, `7` and `_5` also pass NaNs to libm, but NaN payloads, floating-point
exception flags and diagnostics are outside these trials. Circle also
converts integer and Boolean nouns to Float64; these native words require
Float64, so their dtype rejection behavior is not reproduced.

The fixtures include the exact trig magnitude cutoff, signed zeros,
immediate interior neighbors of both inverse endpoints, the successor of one for `acosh`,
infinities, largest finite inputs, `710` and `711`, matrices and empty
arrays with both leading and interior zero dimensions. Extra expected
values check zero signs, unit results, inverse endpoints and hyperbolic
overflow instead of comparing only two spellings of the same kernel.
No performance or compiler optimization claim follows from these phrases.

To evaluate every display, then compare full nouns and the unoptimized
reference path:

```sh
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/circle-words.mojj
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/circle-words.mojj
```
