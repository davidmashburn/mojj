# Linear-storage axis order for dyadic transpose

The [staged Mojj trial](transpose-axis-order.mojj) replaces the rank-by-control
equality table in [transpose-offset-fold](transpose-offset-fold.md). It
passes the resulting `axisOrder` and `checkedUnit` to the same offset
fold, gather and reshape stages.

## Construction

Gather the raveled controls from `iota rank` to normalize negative axes.
Gather performs the same integer conversion and signed range check on
each control as native transpose. Sort a copy of the normalized controls
by gathering it in `numpy.argsort` order. Keep the original order for
the last part of the result.

For `r` source axes, look up the left insertion bound for each integer
from `0` through `r` in the sorted controls using `numpy.searchsorted`.
Subtract adjacent bounds to get the count of each axis. Each such
interval contains exactly the normalized controls equal to that axis.
Reject if any difference exceeds one, including when the source has no
atoms. Stable `numpy.argsort` on the Boolean moved mask puts unmoved
axis indices first while retaining their relative source order. Take
`r - k` entries, where `k` is the control length, and append the
normalized controls in their original order.

For rank five and controls `_1 1`, the sorted controls are `1 4`.
The bounds are `0 0 1 1 1 2`, the counts are `0 1 0 0 1`, and
the final order is `0 2 3 4 1`. Controls `1 _4` both normalize to
axis one, so the count of two triggers the duplicate guard. An empty
control has zero counts and keeps the full source order. At rank zero,
an empty control gives the sole insertion bound `0` and an empty axis
order. A nonempty control at rank zero fails in gather.

The axis stage uses O(r + k + 1) temporary atoms for both valid and invalid
controls. Sorting the controls uses O(k log(k + 1)) comparisons and
searching the bounds uses O(r log(k + 1) + r + 1) work. The retained
Boolean argsort partitions the moved mask in linear time. Both NumPy
words take vector inputs regardless of the source rank. The operations
use Int64 and Bool throughout the axis stage. The offset stage retains
its O(N) peak Int64 offsets per nonempty source cell of N atoms, its
potential O(rN) work, and its intermediate storage limits. No performance
benchmark was run.

## Billing and scope

The parser audit counts 23 distinct leaves for the staged cell and 25
for the vector-left rank lift, matching the previous offset trial's
counts. `numpy.searchsorted` D replaces `equal` D. Indexing the two
prefixes by gather reuses a billed word. No transpose or axis
permutation primitive is used by the staged cell. The audit also checks
that all 20 noun assignments match the typed replay and that the
offset stages are verbatim from the prior trial.

The staged body takes a scalar or vector control cell and a dense
source cell. Its rank lift uses the same vector-left, whole-right
default as native transpose. The explicit right-rank-two tests also
cover frame agreement, padding and empty prototypes. No source atom
passes through an arithmetic operation. The body relies on the offset
fold's empty-shape masking for extents that overflow intermediate
stride products in a nonzero layout. The shared one-row accumulator needs
dense Int64 offsets, and frame padding can expand the output even when
the source cell is empty. Allocation, diagnostic order and malformed
typed noun admission can differ from native transpose.

## Verification

The retained-verb witness calls the axis stages directly and checks
that they return an Int64 vector of exactly the source rank. It then
passes the complete order to native transpose and compares against
native transpose with the original controls. On the pinned macOS arm64
toolchain this matched 689 signed control vectors, including 185
bit-exact accepted results, 16 additional normalization and range
probes, two huge-empty cases including rank 65, and eight rank-frame
cases. The complete staged replay now passes the same checks with
normal optimization, in both default and contraction-disabled modes.
This exercises the actual offset fold and gather after computing the
axis order. The unoptimized build was stopped after ten minutes without
results. Use the optimized commands below. These functional checks do
not measure execution speed.

The [stable positions trial](search-positions.md) reuses all the same
fixtures with a shorter list of required words.

## Reproduce

```sh
pixi run python3 -B tests/trials/primitive-basis/transpose-axis-order-check.py
pixi run python3 -B tests/trials/primitive-basis/transpose-axis-order-check.py --retained-witness
pixi run mojo run -I src tests/trials/primitive-basis/transpose-axis-order.mojo
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/transpose-axis-order.mojo
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/transpose-axis-order.mojj
```
