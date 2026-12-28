# Interpolation by search, gather and selection

[interpolation.mojo](interpolation.mojo) builds nonperiodic linear interpolation
from existing array words. The constructed side calls `Expr` stages; only the
comparison side calls [`numpy_interp`](../../../src/mojj/numpy_interp.mojo).
The host adapter forwards optional fills and passes intermediate nouns between
stages. It does not search or interpolate in a loop.

For sorted knots `xp` and numeric queries `x`, the phrase

```text
(tally of left) minus ((reverse of minus of left) numpy.searchsorted (minus of right))
```

counts the knots less than or equal to each query. Reversing negated knots
makes them ascending, and negation exchanges the lower and upper insertion
bounds. Thus the existing lower-bound `numpy.searchsorted` can find the last
exact duplicate. With `n` knots and insertion counts `upper`, the two gather
indices are `max(0, upper - 1)` and `min(n - 1, upper)`. Both are valid even
outside the knot range or with a single knot. NaN queries receive temporary
indices and are handled by selection later.

Gather the two coordinates and their samples. The reusable `SLOPE`,
`LEFT_SEGMENT` and `RIGHT_SEGMENT` expressions work on coordinate cells
`[query, lower, upper]` and sample cells `[lower, upper]`, preserving every
query frame through `rank 1`. They compute a slope and try the blend anchored
at the lower endpoint, then the upper endpoint if the first result is NaN.
If both fail and the samples compare equal, copy the lower sample.

The final selections restore NaN queries, copy exact samples, handle the
single-knot rule, and apply the two outside fills. False selects the first
atom of each pair and true the second:

```text
pairs is no (append rank 0) yes
mask (gather rank 0 1) pairs
```

Selection copies atoms instead of multiplying by a mask. Signed zero and
signaling or quiet NaN payloads survive copied samples, queries and fills.
At a repeated coordinate the last sample wins; below the first coordinate
the default fill is still the first sample. A singleton returns its sample
for a NaN query, whereas a longer knot vector returns the query's NaN bits.

## Exact comparison domain

The inputs have valid owned Float64 storage, nonempty equal-length knot and
sample vectors, and nondecreasing coordinates without NaNs. Intermediate
shapes and sizes must be representable and allocations must succeed.

For exact interior arithmetic, the trial uses this sufficient domain:

- Knot coordinates and samples are integers of magnitude at most `2^16`.
- Each gap between distinct neighboring coordinates is a power of two.
  Duplicate coordinates are allowed.
- Finite queries have magnitude at most `2^16` and are multiples of `2^-8`.
  NaN and infinite queries are also admitted through the copy path.
- Optional fills may contain any Float64 bit pattern.

Coordinate and sample differences are exact. A segment denominator is a
power of two, so the slope is exact. Scaling the query difference by `2^8`
gives an integer of magnitude at most `2^25`; the sample difference is at
most `2^17`. The product's numerator is at most `2^42`. Adding the anchored
sample needs fewer than 53 significant bits, so the separate multiply/add
agrees with the target's FMA. This is an exactness argument for the stated
domain, not a claim that all finite interpolation is exact.

The copy path has a wider domain: for otherwise valid inputs, queries
outside the knots, exactly at a knot, NaN queries, and single-knot cases do
not depend on the segment arithmetic. Knots may include infinities and
samples may contain arbitrary Float64 bits. The trial includes copied
signaling and quiet NaNs, signed zeros, infinite queries, duplicates,
all-equal coordinates, custom fills, scalars, matrices, tensors, and empty
query shapes. It also exercises finite results from the opposite-anchor
retry, the equal-endpoint fallback, equal infinite samples, and an
overflowing slope with exact endpoints. These extra fixtures do not extend
the exact interior arithmetic domain to arbitrary nonfinite inputs.

## Why this is not a full replacement

The native target uses Float64 FMA for each anchored blend. Existing
multiply and add words materialize two rounded operations. With `e = 2^-27`,
query `1-e`, knots `[0, 1]`, and samples `[-1, e]`, the slope is `1+e`.
The native result is `-2^-54`; the constructed phrase returns positive zero.
The trial asserts the native residual and the constructed zero, checking
the constructed result in both evaluation modes.

Native input validation is also outside the construction. For example,
knots `[0, 1]`, samples `[10]`, and query `-1` return the first fill in the
unguarded pipeline, while `numpy_interp` rejects unequal vector lengths.
The trial asserts that distinction. No equivalence of dtype, shape,
coordinate-order, malformed-storage or allocation errors is claimed.

Each admitted fixture compares the actual typed API result with both
optimized and recursive phrase evaluation, checking the query shape,
Float64 storage type and every atom's bits. Fixture-generation and assertion
loops are separate from the constructed interpolation pipeline.

```sh
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/interpolation.mojo
```
