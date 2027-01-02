# Integrals and derivatives from neighboring samples

[sampled.mojj](sampled.mojj) builds callable, point-free verbs for the
bare, unit-spaced forms of four sampled-data words. The domain here is
one-dimensional Float64 vectors with finite samples, including signed
zero. Intermediate arithmetic may overflow.

| Native word | Phrase | Minimum samples | Result |
| --- | --- | --- | --- |
| `numpy.trapezoid` | `totalArea` | 0 | Float64 scalar |
| `scipy.integrate.trapezoid` | `totalArea` | 0 | Float64 scalar |
| `scipy.integrate.cumulative_trapezoid` | `cumulativeArea` | 1 | Float64 vector of length `n - 1` |
| `numpy.gradient` | `sampledGradient` | 2 | Float64 vector of length `n` |

## Make one panel per adjacent pair

```text
panels is halve of (behead plus curtail)
totalArea is numpy.sum of panels
cumulativeArea is numpy.cumsum of panels
```

Read `panels` as “add each next sample to its previous sample, then
halve.” The interval width is one, so each pair's average is its
trapezoidal area. Behead and curtail align the two ends of every panel.
For `0.0 1.0 4.0 9.0 16.0`, they produce panel areas
`0.5 2.5 6.5 12.5`. The total area is `22.0` and the cumulative areas are
`0.5 3.0 9.5 22.0`.

The [native total](../../../src/mojj/numpy_trapezoid.mojo) and
[native cumulative integral](../../../src/mojj/scipy_cumulative_trapezoid.mojo)
both round each adjacent sum before halving it. The order matters when
`1.0e308 1.0e308` overflows at the addition, so its panel is positive
infinity. Halving both samples first would instead give a finite panel.
At unit spacing, the native multiplication by `1.0` preserves these
finite-input results, and multiplying by `0.5` agrees with division by
`2.0`.

The total retains `numpy.sum` as a leaf because it uses the same
[contiguous pairwise grouping](../../../src/mojj/_pairwise_sum.mojo)
as the native trapezoid kernel. The cumulative integral retains
`numpy.cumsum`, which accumulates from left to right. Their final
answers can differ. The cancellation fixture
`2.0e16 0.0 2.0 0.0 2.0 0.0 2.0 0.0 _2.0e16` has panels
`1.0e16 1.0 1.0 1.0 1.0 1.0 1.0 _1.0e16`. The pairwise total is
`4.0`, while the last cumulative area is `0.0`. A generic fold would
lose this distinction. See [scan-reductions.md](scan-reductions.md).

Empty and singleton inputs have no panels, so `totalArea` returns
positive zero. A singleton cumulative integral returns a typed empty
Float64 vector. Its input must contain at least one sample. Cumulative
addition starts with the first panel and has no positive-zero seed.
`_0.0 _0.0` therefore has cumulative area `_0.0`, although its total
area is `0.0`.

## Integrate each row

```mojj
rowArea is totalArea rank 1
```

With no selected axis, `numpy.trapezoid` uses this definition and
`scipy.integrate.trapezoid` calls it. Rank one keeps each row separate.
The rows `0.0 1.0 4.0` and `9.0 16.0 25.0` give `3.0 33.0`. Without
rank, the first sample of the second row would pair with the first
sample of the first row.

When the compiler recognizes `rowArea`, it can call the native total on
a nonempty finite Float64 array. The shorter `totalArea` qualifies on
vectors only. On the matrix above its three panels span the two rows
and reduce to the single value `27.5`. An explicit axis on the inner
sum changes the phrase and prevents that substitution.

The named word validates Float64 storage and NumPy layout first. Scalars
lack an integration axis. With an explicit or inherited axis, nonfinite
samples or an empty array, it uses the native kernel. In particular, a
shape of `0 3` gives an empty result, whereas `2 0` gives two positive
zeros. Even a very wide empty frame needs no row prototype.
[Status checks](predicate-status/panels.mojo) compare result bits and
floating-point flags with flags initially clear and preset.

## Coordinate lists and initial values

[The typed trial](sampled-list.mojo) wraps each list as a Float64 vector.
For uniform sampling the width is the scalar `dx`. With a coordinate
list, `behead minus curtail` gives the signed width of each interval.
Repeated coordinates give zero width. Decreasing coordinates give
negative width.

```mojj
panels is halve of (left times ((behead plus curtail) of right))
area is numpy.sum of panels
areas is numpy.cumsum of panels
```

The trial passes widths on the left and samples on the right. Multiplying
before halving preserves the written rounding order. An initial zero is
prepended to the cumulative result. Adding it into the running sum could
change the sign of a zero panel. The harness checks both signs of the
initial zero, 127 to 129 panels, and the list API's own rejection of
empty cumulative input, a coordinate count mismatch or a nonzero initial
value. These checks leave validation in the list API.

## Center the interior and use one-sided edges

```text
forwardDifference is behead minus curtail
centeredDifference is halve of ((behead of behead) minus (curtail of curtail))
sampledGradient is ((head of forwardDifference) append centeredDifference) append (tail of forwardDifference)
```

Read `forwardDifference` as “subtract the previous sample from the
next.” At the left edge, take its first value. At the right edge, take
its last. For each interior sample, subtract the sample one place to
its left from the sample one place to its right, then halve. Append
these three pieces to restore one derivative per input sample. The
quadratic input above gives `1.0 2.0 4.0 6.0 7.0`.

This matches the [native gradient](../../../src/mojj/numpy_gradient.mojo)
with unit spacing and its default first-order edges. Two samples give
two copies of the same forward difference and an empty interior. Keep
the subtraction before halving. For `_1.0e308 0.0 1.0e308`, the
interior subtraction overflows to positive infinity. Averaging two
forward differences would stay finite and change the result.

The phrases cover the default monads on the table's finite-vector
domains. They do not establish coordinates, other spacing, explicit
axes, a prepended cumulative initial value, or second-order edges.
The vector trials alone leave NaN payloads, signaling NaNs, malformed
storage, exception text and resource limits unverified. The phrases materialize
intermediate vectors.

## Rerun the comparisons

```sh
pixi run mojo run -I src -I tests tests/trials/primitive-basis/sampled-list.mojo
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/sampled.mojj
pixi run test-primitive-basis-grouped tests/trials/primitive-basis/sampled.mojj
```

Every `source is` block compares a phrase with its native word. Total
area also checks both public spellings. The fixtures include the
minimum valid lengths, signed zeros, ordinary values, cancellation,
and finite samples whose intermediate arithmetic overflows. Total
area also checks 128 and 129 panels across the pairwise kernel's
recursive boundary. The compiled command compares shape, dtype, and
Float64 bits and checks optimized against unoptimized evaluation.
The grouped command compares displayed values. It cannot establish
bit equality by itself.
