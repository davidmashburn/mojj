# Reducing a moved middle axis

[axes.mojj](axes.mojj) extends the whole-array reductions in
[scan-reductions.mojj](scan-reductions.mojj), [centered.mojj](centered.mojj)
and [order-reductions.mojj](order-reductions.mojj) to an explicit middle
axis. It adds axis coverage for existing inventory rows, without claiming
a smaller primitive basis.

For an owned rank-three noun of shape `a b c`, `0 2 1 bind transpose`
moves the middle axis to the end. Applying a scalar-producing lane
reduction at `rank 1` then gives shape `a c`, retaining the original
order within each length-`b` lane. The reference calls use native axis
`1`, including comparisons with its signed spelling `_2`.

| Phrase | Input domain | Result storage |
| --- | --- | --- |
| `sumIntegerMiddle` | Bool or Int64, rank three | Int64 |
| `sumFloatMiddle` | Float64, rank three, `c = 0` or `c > 1` | Float64 |
| `meanFloatMiddle` | Float64, rank three, `c = 0` or `c > 1` | Float64 |
| `sumContiguousMiddle` | Float64, rank three, `c = 1` | Float64 |
| `meanContiguousMiddle` | Float64, rank three, `c = 1` | Float64 |
| `argmaxMiddle` | Bool, Int64 or Float64, rank three, `b > 0` | Int64 |

Integer lanes first widen Bool to Int64, prepend integer zero, and fold
with wrapping `numpy.add`. This also fixes the dtype of singleton and
empty Boolean lanes. The fixtures include both Int64 limits and values
above `2^53`; source atoms do not pass through Float64 storage.

Moving an axis preserves its values but can change the native floating
sum's grouping. The native axis reduction accumulates left to right
when `c > 1`. Prepend positive Float64 zero, reverse the lane, and use
`plus insert` to reproduce that association. Mean divides this sum by
the lane length, selecting a positive quiet NaN for an empty lane.
The nine-element cancellation fixture sums to `6.0` in this order.

When `c = 1`, the original middle-axis lane is already contiguous.
Native sum and mean use the contiguous pairwise kernel, so the two
`ContiguousMiddle` phrases deliberately retain the corresponding bare
NumPy reduction as a leaf. The same nine values sum to `5.0` in that
case. Applying the left-fold phrase to this domain would be incorrect.
When `c = 0`, the result is empty and no native lane is evaluated.

Argmax reverses each lane, stably sorts its indices, takes the final
index, and maps it back to the original lane. This selects the first
maximum, including tied Bool values, Int64 extremes and signed zeros.
The first NaN also wins, matching native argmax. Sorting indices leaves
source dtypes intact. A zero-length selected axis is excluded: native
argmax rejects it even if another dimension is empty. The derived
scalar gather also fails, without promising identical diagnostics.

Empty selected axes, empty outer and trailing frames, wrapping sums,
first ties, NaNs and signed zero have fixtures. These constructions
assume canonical owned storage, representable dimensions and successful
allocation. Empty-frame rank evaluation may allocate a prototype lane,
so enormous zero-volume nouns can have different resource behavior.
The trial does not establish arbitrary-rank axis normalization,
`keepdims`, malformed-noun validation, error text, NaN payload bits or
performance.

The grouped and exact reference runs each check 65 results in 19 blocks.

```sh
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/axes.mojj
pixi run test-primitive-basis-grouped tests/trials/primitive-basis/axes.mojj
```
