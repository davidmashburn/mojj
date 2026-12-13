# Dyadic transpose by folding offsets

The [Mojj trial](transpose-offset-fold.mojj) builds source offsets from the axis
control and source shape. It right-folds two-column rows of output extents and
source strides. Each step stores one suffix's offsets and a sentinel. Aside
from the fixed seed, their length is at most the output atom count plus one.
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
Append seed row `[0, 0]` to the stitched rows. The first zero is a sentinel,
and the second is the offset of the empty suffix. For extent `d` and source
stride `s`, strip the sentinel from the accumulator, form the Cartesian sum
of `s * iota d` and the suffix offsets, ravel, and prepend the sentinel again.
The left digit varies slowest. For example, stride 3 and extent 2 applied to
suffix offsets `0 1 2` give `0 1 2 3 4 5`. Ordinary `plus` rejects the two
vector lengths. `plus table` shares the full right vector across left atoms
and assembles equal-length rows.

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

The fold's largest raw stage has 133 bytes and 27 AST nodes, within the
[parser caps](../../../docs/SYNTAX.md#bounds-and-validation). The fold length
comes from data. The rank adapter still takes a literal, as does `repeat`
(maximum 1024). The parsed adapter is billed separately and applied around the
staged body by the [typed replay](transpose-offset-fold.mojo). Explicit
`Rank` takes `Int.MAX` for `_` and treats negative operands as relative ranks.
The default right cell is whole. An explicit right rank of 2 lifts both staged
and native dyads over matrix frames with prefix agreement, padding and empty
prototypes.

Peak offset construction is O(N) Int64 atoms with several live copies and
per-row overhead. The unchanged axis ordering still builds O(rm) tables for
rank `r` and `m` controls. Work can reach O(rN), for example when singleton
axes precede a wide suffix. The two-column control array and intermediates
need their own storage. In particular, the sentinel requires room for `N+1`
Int64 atoms. At `N = Int.MAX // 8` that final append exceeds the signed byte
limit even though an Int64 source fits on paper. Smaller sources can also run
out of memory. Malformed typed nouns with inactive storage remain a concrete
admission mismatch. These bounds leave a staged-cell substitution on a
restricted domain.

## Evidence

The typed replay checked 9,904 signed control vectors, with exact shape, dtype
and bits on the 188 accepted cases. It also checked frame behavior, rank 65,
huge empty shapes, and the ordinary-plus and malformed storage counterexamples. The CLI frontend replay matched 14 displays across
seven blocks using ahead-of-time Mojo compilation of the submitted cells.
The standard REPL runner hit a 145-second deadline without returning results.
Near-limit nonempty storage and performance were not measured.
