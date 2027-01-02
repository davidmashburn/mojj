# Whole-array mean and centered variance

For a nonempty finite Float64 input, read these whole-array definitions
from the top down.

```text
numpy.mean is numpy.sum divide (tally of ravel)
numpy.var is numpy.mean of square of (right minus numpy.mean)
numpy.std is numpy.sqrt of numpy.var
```

The first line counts all atoms. The second averages squared distances
from the mean. The same pairwise sum runs in both passes, even when
the squared deviations are read directly from the input instead of
stored in a temporary array. [The tree proof](../lean-rewrite-checks/README.md#whole-array-mean-and-population-variance)
spells out what must agree between the two evaluations.

For empty inputs or an explicit or inherited axis, the named mean
and variance keep their native behavior. Variance also takes that path
for nonfinite values. The mean definition works with infinities and
NaNs. An array follows exactly the same addition tree and divides by
the same positive count. For a scalar both paths add positive zero
and only the written phrase divides the result by one. The
[status probe](predicate-status/statistics.mojo) checks both compiler
modes, including signaling NaNs, distinct payloads across the pairwise
split and a finite input whose first pass overflows in both directions.

The compiler also recognizes `rawMean` and `spread` in the trial below.
It can evaluate either with the corresponding native word under the
same conditions. The sum and both means must use the whole array.
A different divisor, a selected axis, or the opposite subtraction order
leaves the written operations in place. So does an integer input, for
which the written sum divided by the count can succeed even though
`numpy.mean` requires Float64.

## Extending the construction to empty inputs

[centered.mojj](centered.mojj) constructs bare `numpy.mean`, `numpy.var`,
and `numpy.std` for canonical Float64 nouns. Each phrase is a callable
verb. None captures a particular source noun. `numpy.sum` remains a leaf.

```text
atomCount is tally of ravel
rawMean is numpy.sum divide atomCount
quietNan is abs of (0.0: divide 0.0:)
meanAll is ((0 bind equal) of atomCount) gather (rawMean append quietNan)
centered is identity minus meanAll
varianceAll is rawMean of square of centered
stdAll is sqrt of varianceAll
```

Read `rawMean` as “sum every atom, then divide by the atom count.”
Ravel makes the count independent of rank. A scalar has one atom, and
an empty array has none. Ordinary `divide` converts the integer count
to Float64 and performs the same scalar division as the native kernel.

`meanAll` selects a positive quiet NaN when the count is zero. This
detail follows [the native mean](../../../src/mojj/numpy_reductions.mojo).
Its empty lane returns `nan[DType.float64]()` explicitly. The sign of the NaN from
`0.0 / 0.0` can depend on the machine. The selection evaluates both
choices. It preserves the original NaN result for a nonempty all-NaN
input. A singleton negative zero becomes positive zero because the
native sum includes a positive-zero additive identity.

Read the next two lines as “subtract the whole-array mean, then average the
squared deviations.” [The native variance](../../../src/mojj/numpy_statistics.mojo)
does the same two passes, using an explicitly rounded product for each
square. Here, `square` materializes the Float64 deviations' squares
before summing them. `varianceAll` uses **rawMean**, because the native
empty variance performs the zero division and retains its NaN sign.
`stdAll` takes the square root of that result, as the native standard
deviation does.

Keeping `numpy.sum` preserves the grouping of rounded additions.
Both native passes use the [fixed contiguous pairwise grouping](../../../src/mojj/_pairwise_sum.mojo).
A sequential fold, a one-pass running variance, or the algebraic
formula `mean(square(y)) - square(mean(y))` need not agree. The trial
includes cancellation in a nine-atom input, a 129-atom input crossing
the pairwise kernel's recursive boundary, and large nearby values that
make the subtraction-of-squares formula lose the variance. It also
includes matrices, scalar and vector signed zeros, empty higher-rank
arrays, generated positive and negative quiet NaNs, and infinity.

The result is a Float64 scalar for any supported input rank. This
construction covers the one-argument population variance (`ddof=0`)
and standard deviation. It does not establish explicit-axis or
`keepdims` behavior, arbitrary NaN payloads, signaling NaNs, malformed
storage, matching exception text, or equal resource limits. The phrases
materialize intermediates.

## Reproduce

```sh
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/centered.mojj
pixi run test-primitive-basis-grouped tests/trials/primitive-basis/centered.mojj
```

The compiled check compares shape, dtype, and every Float64 bit in each
source block, including NaN signs and signed zero. The display check
alone cannot distinguish those bit patterns.
