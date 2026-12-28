# Constant-priority flooding on a row

[The runnable trial](flood-row.mojj) constructs a useful fragment of `flood`
without calling `flood` in the candidate: grow labels from **any nonempty set
of markers on one row**, with constant queue priority. It covers identity and
incrementing child labels. Marker values are inputs; they are neither a fixed
set of labels nor a lookup table.

The native implementation enqueues seeds in row-major order, pops equal
priorities FIFO, and labels an unmarked neighbor when that neighbor is
enqueued. With constant priority, this is multi-source breadth-first growth.
Each cell therefore belongs to its nearest seed; an equal-distance tie belongs
to the seed farther left. The seed's numeric label does not break ties.

## Domain and result

Both native arguments must be valid dense Bool or Int64 nouns of shape `1 n`,
with `n >= 1`. Heights are bytes, `0` through `255`. Seed labels are zero or
positive, with at least one positive label. The references are:

- `identity flood identity` on constant-height rows;
- `(0 bind times) flood identity` on arbitrary byte-height rows;
- `(0 bind times) flood increment` on arbitrary byte-height rows.

The result preserves shape `1 n` and has Int64 label storage, including when
the seed noun is Bool. Identity child labels may use the full positive Int64
range. For incrementing labels, the stated safe domain additionally requires
each seed label plus `n - 1` to fit Int64. Index arithmetic requires
`n <= Int64.MAX // 2`; actual storage and allocation limits are tighter.

This is **not a definition of the general conjunction**. The candidate does
not validate the height argument, shape agreement, malformed storage, missing
seeds or invalid labels. It supplies no general priority or child-label verb
parameter and does not reproduce native diagnostics outside this domain.

## Two scans and a selection

The helpers are point-free verbs:

```text
sites is iota of tally
marked is unequal bind 0
leftMarkers is (maximum insert prefix) of ((increment of sites) times marked)
leftGap is (increment of sites) minus leftMarkers
leftDistance is leftGap plus (tally times ((equal bind 0) of leftMarkers))
rightDistance is reverse of leftDistance of reverse
nearerSites is ((iota of tally of left) minus left) plus ((right less left) times (left plus right))
fromSites is (shape of left) reshape (right gather ((plus bind 0) of ravel of left))
```

`leftMarkers` scans the one-based marker positions with maximum. Zero means
that no marker has been encountered. Subtracting the latest position from
the current one gives the distance to the closest marker on the left. An
absent marker gets an additional penalty of `n`, so its distance is larger
than every genuine row distance. Reverse, apply the same verb, and reverse
back to get the distance on the right.

For example, seeds `0 0 1 0 0` yield left distances `6 7 0 1 2` and right
distances `2 1 0 7 6`. At each cell, `nearerSites` starts from the left
candidate `i - leftDistance`. When the right distance is strictly smaller,
adding both distances changes that index to `i + rightDistance`. A tie keeps
the left candidate. At least one side is present, so the chosen index is
always valid and points at a positive seed.

The two distance arrays are deliberately staged as nouns:

```text
row is ravel source
leftGaps is leftDistance row
rightGaps is rightDistance row
winners is leftGaps nearerSites rightGaps
derived is source fromSites winners
```

`fromSites` gathers the original marker values, coerces Bool labels to Int64
with `plus bind 0`, and restores the original shape. Marker values otherwise
take no part in the index arithmetic. To increment each child label, use the
same winners and add the smaller distance:

```text
derived is (source fromSites winners) plus ((shape source) reshape (leftGaps minimum rightGaps))
```

The repeated nearest-marker pattern is expressed as array scans. It does not
run a hidden flood implementation, encode source/output examples, or ask the
host to choose an expression from the input. The retained leaves include
`iota`, `tally`, comparisons, arithmetic, `maximum`, `minimum`, `insert`,
`prefix`, `reverse`, `gather`, `ravel`, `shape` and `reshape`, plus literal
zero. This is a reduction of the named flooding fragment, not a minimum-basis
claim.

Staging matters: ordinary alias expansion of a combined all-in-one verb
exceeded Mojj's 512-byte expression limit. Every staged phrase in this trial
fits; the longest expanded phrase is 277 bytes. No whole-context callable
replacement is claimed. Generic prefix evaluation and repeated alias
expansion may allocate and repeat work; no performance or allocation
improvement has been measured.

## Verification

The trial contains 15 source blocks with a staged result, the corresponding
native `flood` phrase, and an explicit expected noun in each block. Cases
include odd and even seed gaps, three competing seeds, label values whose
ordering disagrees with seed order, leading and trailing zeros, one seed,
adjacent seeds, all-seeded rows, Bool storage, a one-cell row, and Int64.MAX
identity labels.

[FloodRow.lean](../lean-rewrite-checks/FloodRow.lean) proves the scan
selects the nearest marker and breaks ties to the left for every cell
of an arbitrary finite row with at least one marker. It also relates the
gathered label and distance to the incremented label over mathematical
integers. It does not model queue operations, Int64 overflow or Mojj’s
array implementation.

[FloodWaves.lean](../lean-rewrite-checks/FloodWaves.lean) relates the scan
to the first possible arrival from each seed. After `d` steps a seed can
reach exactly the cells within distance `d`. Expanding parents in FIFO order
and removing candidates without reordering preserves leftmost priority.

[FloodQueue.lean](../lean-rewrite-checks/FloodQueue.lean) marks each new
cell before checking the next candidate in the same layer. Even with this
rejection rule, every cell is reached within `width - 1` steps.
[FloodOwner.lean](../lean-rewrite-checks/FloodOwner.lean) proves that the
accepted seed and layer at each cell agree with the two scans. The proof
covers the functional queue on a constant-priority row with at least one
seed. It leaves the mutable byte queue and general priorities open.

An independent Python model compared the scan formulas against FIFO
labeling for all 8,178 nonempty marker masks of widths 1 through 12.
All-one, ascending and descending marker labels with both child policies
gave 49,068 matching comparisons. The native grouped and exact reference
checks each matched all 45 results in the 15 blocks. These checks do
not cover invalid inputs, resource limits or performance.

```sh
pixi run test-primitive-basis-grouped tests/trials/primitive-basis/flood-row.mojj
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/flood-row.mojj
```
