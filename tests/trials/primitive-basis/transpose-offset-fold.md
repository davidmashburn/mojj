# Dyadic transpose by folding offsets

The [Mojj trial](transpose-offset-fold.mojj) builds source offsets from the axis
control and source shape. It right-folds two-column rows of output extents and
source strides. Each step stores one suffix's offsets as a one-row matrix.
The final gather moves the original atoms.

## Construction

Keep the axis-order stages from [transpose-basis-cells](transpose-basis-cells.mojj).
Gathering from `iota rank` normalizes negative controls and rejects out-of-range
values with the same integer-control conversion as native transpose. Count
hits after normalization, so `1 _1` on rank two raises. Sort keys put unlisted
axes first in source order and listed axes last in control order. An empty list
keeps source order. The duplicate check feeds the stride scan so it also runs
for an empty source.

Mask every extent to zero when any source extent is zero, before computing
suffix-product strides. Keep the original permuted shape for the result.
Append seed row `[0, 0]` to the stitched rows. `head` yields the scalar
offset zero from that seed vector and the whole offset row from each later
matrix. For extent `d` and source stride `s`, form the Cartesian sum of
`s * iota d` and `head` of the accumulator. Ravel the table, prepend `1`
to its shape, and reshape the vector to a one-row matrix, including a
`[1,0]` matrix for an empty vector. Finish with `ravel head` to extract the
offsets. The left digit varies slowest. For example, stride 3 and extent 2
applied to suffix offsets `0 1 2` give `0 1 2 3 4 5`. `plus table` shares
the full right vector across left atoms and assembles equal-length rows.

By induction, the suffix offsets are in output order and each offset is the
sum of its output digits times their source strides. For a nonempty source of
`N` atoms, the offsets and partial sums are in `[0,N)`. This keeps the scan,
multiply and add exact in Int64 without a Float64 quotient. A scalar uses only
the seed. An empty shape uses zero-length digit lists, including for extents
like `[0, Int.MAX, 2]`. Gather and reshape preserve Bool, Int64 and Float64 bits.

## Billing and limits

The actual session parser and read-only [ledger walker](phrase-ledger/ledger.py)
bill **23** leaves for the staged cell and **25** with `rank _ 1 _`. Relative to
the existing dyadic 24/26, the changes are to remove `residue/D`,
`numpy.cumsum/M` and `axis/M`, and add `stitch/D` and `tail/M`. All nonliteral
leaves occur in the retained baseline. [Packed](transpose-basis-packed.mojj)
bills 16 for a monadic recipe that calls the retained NumPy transpose kernel.
The [basis docs](../../../docs/PRIMITIVE-BASIS.md) give 13 for a bounded rank-two
monad. Those figures cover different targets.

The fold's largest raw stage has 162 bytes and 34 AST nodes, within the
[parser caps](../../../docs/SYNTAX.md#bounds-and-validation). The fold length
comes from data. The rank adapter still takes a literal, as does `repeat`
(maximum 1024). The parsed adapter is billed separately and applied around the
staged body by the [typed replay](transpose-offset-fold.mojo). Explicit
`Rank` takes `Int.MAX` for `_` and treats negative operands as relative ranks.
The default right cell is whole. An explicit right rank of 2 lifts both staged
and native dyads over matrix frames with prefix agreement, padding and empty
prototypes.

For each nonempty source cell of `N` atoms, peak offset construction is
O(N) Int64 atoms with several live copies and per-row overhead. The axis
ordering still builds O(rm) tables for rank `r` and `m` controls, and the
two-column control array and intermediates require their own storage. Work
can reach O(rN) when singleton axes precede a wide suffix. The earlier
sentinel stage at `ca8e421` appended an extra Int64 atom: at
`N = Int.MAX // 8`, the `N+1` row exceeds the signed byte limit even though
the Int64 source fits by byte count. The one-row matrix removes that append
using already billed `append` D, `reshape` D, `shape` M and Bool scalar `1`.
Dense offsets still need Int64 storage. A wide Bool cell can pass its own
byte check while its offset vector exceeds the Int64 byte limit, and list
capacity and live copies can exhaust memory earlier.

The rank adapter pads cells to the maximum extent on each axis. Its dense
output requires the frame product times the product of those extents, at the
output atom width. With controls `[[-2],[-1]]`, a zero-atom Bool source of
shape `[0,2]` yields cells of shapes `[2,0]` and `[0,2]`, assembled as
`[2,2,2]` with eight false atoms. Mixed orders can overflow the framed shape
even when each cell is empty, as with controls `[[0],[1]]` and source shape
`[0,Int.MAX,2]`.

Native transpose validates storage that staged ravel and gather can discard.
A control of Int64 scalar `0` with an inactive Float64 buffer element is
rejected by native transpose, while the staged body uses the active axis and
transposes the source. An analogous mismatch exists for malformed source
storage. The trial covers a restricted staged-cell substitution for canonical
dense numeric nouns with representable intermediates and available storage.

## Evidence

The independently replayed one-row body checked 9,904 signed control vectors,
with exact shape, dtype and bits on the 188 accepted cases. It also checked
frame behavior, rank 65, huge empty shapes, and the ordinary-plus and malformed
source counterexamples. All 19 staged assignments match between that typed
body and each of the seven authored blocks. A focused typed replay passed
the eight padded Bool atoms, framed shape overflow, and malformed control
cases above.

The one-row trial matched four displays across two authored blocks, one
nonempty and one empty, by compiling cells emitted by the CLI frontend
ahead of time. The earlier sentinel version matched 14 displays across
seven blocks with the same replay method. Its standard REPL run hit a
145-second deadline without returning results. The standard transport for
the one-row trial, near-limit nonempty storage and performance remain
unmeasured.
