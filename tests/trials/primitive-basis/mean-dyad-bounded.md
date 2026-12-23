# Bounded staged dyadic mean

Native dyadic `mean` builds the Plus table first, then divides it by copy
ranked over left cells of rank one and the entire right noun. The [source
fixture](mean-dyad-bounded.mojj) sequences the same Plus table, a staged
denominator and division. Its input uses a rank-one count vector. The [typed
replay](mean-dyad-bounded.mojo) applies rank to the denominator alone, using
`_ 1 _`, then applies the native fork. Ranking the whole fork would also
change the numerator, as demonstrated by the rank-two control.

The parser bills 23 leaves in the denominator and 25 through the quotient.
The quotient adds dyadic Insert and dyadic Divide. The rank schema and the
Float64 specification `[∞,1,∞]` bring the total to 27. The earlier checked-copy
denominator gives 25, 27 and 29 respectively. Native `mean` D expands to
`modifier/INSERT/D`, `PLUS/D`, `DIVIDE/D` and `TALLY/D`. The staged denominator
excludes both tally arms. It uses retained operations for count conversion,
checked sum and product, cumulative ends, binary search, gather and reshape.

## Bounds and domain

For an array control with shape `F + [n]`, the numerator shape is `F + [n] + Y`,
where `Y` is the right shape. Copy's denominator assembles cells with leading
extent `T`, the maximum actual copy total or the prototype total when the
frame is empty. Prefix agreement forces `T = n`. For an array right noun,
copy also requires `n = Y[0]` and agreement forces equal right extents. An
empty left frame supplies a zero-count prototype and forces `n = 0` on
success. For scalar control and a right leading extent `m`, agreement forces
`round(control) * m = m`. The guard checks for a cell exceeding the relevant
bound before constructing sites. Under-length cells and shifted-axis
disagreement still reach the ordinary prefix-agreement check.

A nonempty array cell with positive total scans `m` Int64 entries and
constructs one Int64 position per copied item. A successful result has at
least `m` atoms from the numerator and at least the cell total from the
denominator. Empty arrays and zero totals skip the scan and positions.
Scalar source uses zero scan entries and one constant lookup. The requested
logical element counts of the nonconstant Int64 vectors therefore fit
whenever the native Float64 result does. This removes the old Bool-output
logical byte gap for dyadic mean.

The reshape conversion and zero-volume count probe reject the same invalid
integer controls. A nonnegative sum fits in either addition order exactly
when the mathematical total fits. After the checked sum, factor and bound,
the scanned prefixes stay in range. Searchsorted selects the first end at
or above the one-based site, skipping zero counts. Selection and final
reshape preserve cell bits and dtype and check the native cell shape.
Receiving the same cells, rank assembly and division produce the same
checked outcomes and result bits given successful allocations and the pinned
arithmetic. The leading bound can reject earlier with different diagnostics.

The pinned List growth rule still gives an allocation-capacity counterexample.
Take scalar count `1` and a Bool source of length `2^59 + 1`. Native's Float64
numerator and result require `2^62 + 8` bytes each, and its Bool denominator
can grow to capacity `2^60` bytes. The staged scan reshape appends Int64s to a
List whose doubled capacity reaches `2^60` entries, or `2^63` bytes. This
exceeds signed size arithmetic. The example is capacity arithmetic based on
the pinned List implementation and finite growth probes. Physical allocations
at this scale were skipped. Zero volume also leaves rank costs. A control
shape `[k,0]` with a scalar right noun can retain `k` empty cell descriptors,
and an empty frame `[0,n]` can allocate a length-`n` prototype before rejecting.
The typed wrapper exercises rank behavior. A single callable source dyad and
whole-context substitution remain open.

## Splitting count conversion and skipping uniform indices

The [split trial](mean-dyad-split.mojj) removes two specific capacity
obstructions. It spends four more leaves, counting 27 for the denominator,
29 through the quotient and 31 with rank. Append also constructs the empty
seed shape from scalar zero, so the Bool vector literal drops out. The
ledger's original menu and its minima are unchanged.

**Scalar control, array source.** For a source with atoms and leading
extent m, the existing guard requires the nonnegative converted count
times m to be at most m. Thus the total is zero or m. Take that many
source items directly. The scan and site lists are empty. With zero total
the ordinary quotient still checks prefix agreement. With count one,
a Bool source of length `2^59 + 1` now needs no equally long Int64 index
buffer. The direct take, append and final reshape preserve the source
dtype. They still make extra copies. On a zero-volume source, take zero
and restore the checked leading extent by reshaping the empty result.

**Vector control.** The native integer-control list grows by appending.
Under the pinned [capacity model](copy-segmented.md), when its signed
byte capacity fits, n is at most `2^59`. The original conversion appends
a zero extent to an n-entry shape. At the limit that can double capacity
to `2^60` Int64 entries. Instead split the raveled controls, convert
each part with the same empty reshape and join the two integer lists.
Each shape now has at most `2^58` entries before its trailing zero.
The combined list grows to at most `2^59` entries. On accepted array
cells, the scan and position lengths are each at most n. A scalar source
still uses a single lookup regardless of the total.

The cut uses Mojj’s tolerant floor of half the Float64 conversion of n.
For example, at n = `2^45 + 1` the cut is `2^44 + 1`, one above the
mathematical floor. Put L = `2^58`. Rounding n to nearest cannot
move it farther than the distance to either exactly representable
endpoint 0 or 2L. Consequently the rounded value lies between
max(0, 2n − 2L) and min(2n, 2L). Halving gives integer bounds
max(0, n − L) and min(n, L), so both floor and ceiling lie inside
them. The typed check probes offsets −128 through 128 around every
power of two up to the limit.

These are individual-buffer bounds for these stages. They do not bound
peak live memory, eliminate the other rank costs, match error messages
or express the whole fork as one parsed dyad. No huge arrays were allocated.

## Reproduction

```sh
pixi run python3 -B tests/trials/primitive-basis/mean-dyad-bounded.py
pixi run python3 -B tests/trials/primitive-basis/mean-dyad-bounded.py --split
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/mean-dyad-split.mojj
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/mean-dyad-bounded.mojj
```

The Python entry point audits the actual parser and builds the typed replay
from the authored denominator stages with contraction disabled. Earlier independent
review compared the original bounded and legacy candidates against native over 3,944 input
pairs, yielding 366 exact successes and 3,578 common rejections, plus 12
focused cases. Sixteen enumerated large nonempty cases were skipped for
allocation feasibility. These counts report finite review on the pinned
arm64 macOS build. Each tracked run also compares its chosen candidate to native mean on
1,576 pairs. These combine scalar counts from −1 to 3 and every ternary
count vector through length five with a scalar, Float64 and Bool vectors
and an empty matrix. Each matched 298 results by shape and Float64 bits
and rejected the remaining 1,278 calls in common with native mean.
