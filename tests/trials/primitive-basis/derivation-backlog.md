# Gather–shape derivation backlog

Candidates from [inventory.md](inventory.md) that are still **native-only** (or API-only in phrases) but plausibly expressible as `outShape reshape sourceFlat gather ravel source`, as compositions of such trials, or as `reverse of shape` plus watershed indexing. **`numpy_permutations`** and **`numpy_flip`** exports are prioritized.

| # | Word | Status | Feasibility / next step |
| --- | --- | --- | --- |
| 1 | `numpy.transpose` (rank-2, reverse all axes) | [transpose.mojj](transpose.mojj) | **Proven** on 2×3 and empty 2×0 / 0×2; matches `\|:` and monadic native `numpy.transpose`. |
| 2 | `numpy.transpose` (rank-3, reverse all axes) | [transpose-rank3.mojj](transpose-rank3.mojj) | **Proven** on 2×2×2; peel trailing width then middle/leading coordinates. Exhaust: [transpose-rank3.mojo](transpose-rank3.mojo). |
| 3 | `numpy.fliplr` | [fliplr.mojj](fliplr.mojj) | **Proven** rank-2 axis-1 reverse; flat index `outRow * width + (width - 1 - outCol)`. |
| 4 | `numpy.flipud` | [flipud.mojj](flipud.mojj) | **Proven** rank-2 axis-0 reverse; `(outHeight - 1 - outRow) * width + outCol` via `rowPart`. Exhaust: [flipud.mojo](flipud.mojo). |
| 5 | `numpy.flip` (all axes, ranks 2 and 3) | [flip-rank2-all.mojj](flip-rank2-all.mojj), [flip-rank2-compose.mojj](flip-rank2-compose.mojj), [flip-rank3.mojj](flip-rank3.mojj) | **Rank 2:** gather map and `numpy.flipud numpy.fliplr` match on 2×3 and empty 2×0 / 0×2. **Rank 3:** `shape reshape (reverse of ravel)` matches on 2×2×2, 2×1×3, and empty 2×0×3. |
| 6 | `numpy_swapaxes` | [swapaxes-rank2.mojj](swapaxes-rank2.mojj), [swapaxes-rank2-compose.mojj](swapaxes-rank2-compose.mojj) | **Rank-2 `(0,1)` witness:** `1 0 bind transpose` sets the output axis order explicitly. It matches `0 bind transpose`, monadic `numpy.transpose`, and the gather using `col + row * width` indices on rectangular, singleton, and empty matrices. `numpy_swapaxes` is typed-only. [Rank-three witness](swapaxes-rank3.mojj) gathers whole trailing cells to swap axes 0 and 1. The [ten-leaf pair swap](swapaxes-single.md) takes two signed axes and uses runtime rank. It matched the typed export and coordinate oracle on 158,184 cases. The trial documents control and shape-admission differences. |
| 7 | `numpy_moveaxis` | [moveaxis-rank2.mojj](moveaxis-rank2.mojj), [swapaxes-rank2.mojj](swapaxes-rank2.mojj) | **Proven (rank-2 swap):** `moveAxis is (axisOrder of left) transpose right` with `axisOrder is (rotate bind 0 1) of (tail minus head)` — mirrors typed `numpy_moveaxis` semantics for axes `0`↔`1` without calling the export. Parser still rejects the `numpy_moveaxis` word in phrases. The [single-axis derivation](moveaxis-single.md) handles signed source and destination axes with one ten-leaf phrase. All signed pairs matched for the tested ranks 1–4 and extents 0–3. The note records invalid controls and two shape-admission differences. The [simultaneous axis-list trial](moveaxis-list.md) places each source axis at its paired destination and preserves the order of unmoved axes. Its typed sweep checks 64,692 cases and 606 invalid controls. |
| 8 | `numpy.transpose` (`axes` list) | [Rank-three axis-list trial](transpose-axis-list-rank3.md) | The rank-three trial covers all six permutations of `0 1 2`. The [rank-generic gather](transpose-gather-generic.md) also handles signed axes and checks that each axis occurs exactly once. The typed replay covers 80,892 valid comparisons and 29,775 acceptance/rejection controls. Overflow, resource limits, and non-vector controls remain open. |
| 9 | `numpy.flip` (one signed axis) | [Signed-axis derivation and replay](flip-single-axis.md), [rank-3 middle axis](flip-rank3-middle.mojj) | The six-meaning phrase moves the selected axis to the front, reverses it, and restores the axis order. The typed sweep covers every signed axis at ranks 1–4. The fixed rank-3 middle-axis phrase takes three meanings. |
| 10 | `rot90` (NumPy) | [Fixed quarter turn](rot90.mojj), [caller-supplied count](rot90-count.md) | The ten-leaf matrix phrase rotates an integer index grid and gathers once. The typed trial checks signed counts including both Int64 extrema. Other ranks and selectable rotation planes remain open. |

Mirroring every coordinate of a nonempty row-major array sends flat index `i` to `n - 1 - i`, where `n` is the atom count. The rank-3 flip-all phrase therefore ravels, reverses, and restores the original shape. It uses four leaves (`shape`, `reshape`, `reverse`, `ravel`) and fits the parser's 64-node limit.

For row 9, `flipMiddle is reverse rank 2` treats shape `h w d` as `h` cells of shape `w d`. Monadic `reverse` reverses each cell's leading `w` axis while carrying all `d` atoms of each row together: output `[i,j,k]` comes from input `[i,w-1-j,k]`. The `h` frame is retained. This is a fixed rank-3 middle-axis derivation, separate from the rank-3 swap and flip-all witnesses. Under the [counting rules](../../../docs/PRIMITIVE-BASIS-COUNTING.md), its **three-leaf upper bound** is monadic `reverse`, the `rank` conjunction, and the Int64 rank literal `2`; binding and application are free. Fixture construction and reference calls are not part of the derivation. This establishes neither minimality nor a whole-word bound for `numpy.flip`.

The [phrase trial](flip-rank3-middle.mojj) compares 9 source blocks (18 displayed results) with phrase-callable `numpy.fliplr`, the axis-1 reference. Fixtures include asymmetric multi-atom trailing rows, Bool/Int64/Float64 data, each singleton position, and each zero-axis position. The [typed check](flip-rank3-middle.mojo) evaluates the parsed `Expr["reverse rank 2"]` itself against both signed `numpy_flip` calls over all 125 shapes with extents 0 through 4: **375 input nouns, 750 signed-axis comparisons**. It asserts shape, dtype, and atoms for every shape/dtype combination, with bitwise Float64 comparison including signed zeros, infinities, and NaN payloads. These are bounded fixtures, not exhaustive atom values; other ranks, other axes, invalid controls, and resource limits remain untested. Run only this trial and its companion:

```sh
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/flip-rank3-middle.mojj
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/flip-rank3-middle.mojo
```

## Related gather–shape targets (inventory `native-only`, lower priority)

| Word | Feasibility |
| --- | --- |
| `transpose` / `\|:` (J) | Same trials as `numpy.transpose` where semantics align; [transpose.mojj](transpose.mojj) already contrasts both. |
| `reverse` (J monad) | **Proven** 1-D mirror — [reverse-1d.mojj](reverse-1d.mojj). **Rank-2** leading-axis mirror (not `numpy.flip`) — [reverse-2d.mojj](reverse-2d.mojj); matches `reverse` and `\|.` on 2×3 and empty shapes. |
| `numpy.take` | **Proven** flat gather — [reindex.mojo](reindex.mojo). |
| `numpy.take_along_axis` | [Per-row gather](take-along-rows.md) uses `gather rank 1` for matrices with equal row counts. It matched 5,562 valid evaluations. Singleton-row broadcasting, some empty shapes, and index dtype and rank checks differ from the public operation. |
| `diagonal` | [Rank-two main diagonal](diagonal-gather.md) uses nine billed meanings. For each site on the shorter axis it gathers `i + i * width` from the ravel. The typed trial checks 117 matrices, including extreme empty shapes. The phrase accepts some other ranks that Mojj’s native diagonal rejects. Higher-rank diagonals remain open. |

## Selection rationale

Ten rows cover the **NumPy permutation + flip** surface from inventory (`numpy.transpose`, `numpy_swapaxes`, `numpy_moveaxis`, `numpy.flip`, `numpy.flipud`, `numpy.fliplr`) plus **`rot90`** as the usual composition benchmark. The rank-2 swap witness covers both move directions and both same-axis identities without calling the typed `numpy_moveaxis` export. Row 7 covers a single signed move and simultaneous moves with paired source and destination lists. The simultaneous trial records two shapes that the phrase accepts and the typed operation rejects. Row 8 generates gather indices from a signed permutation using the same staged phrases at every tested rank, including ranks 0 and 16. Row 9 accepts a signed flip axis. Each trial records its tested ranks and resource limits.

## Open inventory topics

The two `open` rows in the [basis-wide inventory](inventory.md#basis-wide-not-a-single-word) remain open for different reasons: one lacks a whole-language bound; the other lacks coverage of both valences against a common leaf set.

### Whole-language primitive basis

[The basis study](../../../docs/PRIMITIVE-BASIS.md) bounds fragments under different assumptions. [Shape vs SPUC](shape-lower-bound.md) shows that shape-preserving unary wiring cannot express monadic `tally`, not that `shape` is indispensable. [The reduction note](reduction-lower-bound.md) examines a different restriction: finite wiring over dyadic `plus`. That restriction does not rule out replacing `insert` with another operation that aggregates a variable number of items.

Three gaps keep these results from establishing a whole-language basis:

- **Shared leaves:** The thirteen-leaf [rank-two transpose phrase](transpose.mojj) and the four-leaf [monadic tally phrase](tally.mojj) both bill monadic `shape`. They use sixteen distinct billed leaves together, not seventeen. The union still contains `iota` and monadic `reverse`, and neither trial derives the dyad of its target.
- **Generated controls:** [The reindex sweep](reindex.mojo) verifies atom motion with a valid index tensor and dense round trips in host code; it does not supply a phrase for generating indices or packing and unpacking nouns. The [scan-based `iota` witness](iota-open.md) trades `iota` for other leaves and accepts nonnegative extents, but does not match signed controls. The [rank-four permutation witness](transpose-nd-algorithm.md) has a mixed-radix loop in Mojo, not a rank-generic phrase.
- **Scope:** [The `matmul` note](matmul-open.md) distinguishes a phrase-visible dyad with backend-dependent bits from typed-only provider APIs. A phrase-only census can exclude the latter as host operations. It still has to say whether `matmul` is retained as a leaf or excluded from the target domain.

The [phrase ledger](phrase-ledger/README.md) splits valences and expands
sugar against the actual parser. It has 221 target rows and 206 baseline
leaves. The eight-arm experiment retains 198 before recipe literals, and
the union of all recorded regular witnesses and adapters has 202 leaves.
The constructed-zero copy and mean options share leaves already in that
union. The [named delegation calculation](phrase-ledger/README.md#conditional-named-delegation)
gives 204 baseline and 199 expanded leaves with the fixed-axis flips and
conjugation with its dtype check, or 202 baseline and 197 expanded with both named
reflected comparisons also enabled. These figures assume that each named
operation preserves its public behavior. The [selection audit](phrase-selection/README.md)
compares the historical and current menus. Ten whole-substitution gaps remain in the
experiment. All five monads now have certified values and rank on canonical
dense nouns with representable intermediates. Five dyads lack replacements.
For two of them the [rank obstruction](square-double.md#why-the-two-boolean-dyads-cannot-both-be-removed)
rules out a single retained verb in the current grammar even when the
other dyad is available. The proof also covers six additional dyads.
The [ledger](phrase-ledger/README.md#fixed-inline-substitution) rules out
fixed inline replacements for all eight withheld primitive arms if every
enclosing source tree must still fit. The separate 512-byte argument
also excludes both `mean` arms for fixed text in unchanged contexts.
Less restrictive definitions of substitution remain open.

The [take-versus-gather witness](take-vs-gather.mojj) uses twelve leaves, and
the generated replay checks the complete rank-two 0–3 extent grid across all
three dtypes, including empties. Its union with the older four-leaf tally
witness is fifteen. The shared proposal still retains both gather and ravel
for their own public targets. [Exact leaf unions](phrase-ledger/outputs/ledger.md)

**What would close it:** Fix the targets and the allowed leaves under the [counting and equivalence rules](../../../docs/PRIMITIVE-BASIS-COUNTING.md). Searching subsets of existing phrase meanings and admitting new kernels are different minimization problems. For each target, record a retained leaf, free wiring, or a runnable replacement whose dependencies expand to the same candidate set. Keep actual arguments separate from billed literals; a precomputed index tensor is only free when the target itself takes that tensor. This gives a sufficient basis once every in-scope target is covered. To call it inclusion-minimal, show that dropping any member loses a target; to call it minimum-cardinality, rule out every smaller allowed set. The current fragment bounds prove neither.

### Ambivalent public verbs

`MD` lists two meanings under one spelling. `trial-linked` says a trial exists; it does not say both meanings can be eliminated from a common leaf set.

| Word | What the trials show | What still needs to be accounted for |
| --- | --- | --- |
| `square` / `nand`, `double` / `nor` | Reflex and guarded Boolean compositions match direct dense-noun outcomes. An atomic `bind plus` wrapper restores the arithmetic monads' rank. [Arithmetic and Boolean trials](square-double.md) | Whole-noun Boolean composition changes operand ranks. Direct atomic rank lift changes a valid empty-frame outcome. Nested compositions can admit the original names while rejecting inline definitions, and diagnostics can differ. |
| `tally` and `mean` | The five-leaf tally monad and seven-leaf mean monad preserve canonical dense numeric outcomes and monadic rank. [Tally and mean argument](tally-mean.md) | Parser depth, descriptions and intermediate allocations distinguish inline substitutes. Dyadic mean needs the copy behavior of its denominator. |
| `copy` (`TALLY/D`) | A 25-leaf staged cell validates and broadcasts counts, searches cumulative ends, and gathers source cells. Two more leaves supply the rank specification. A 12-leaf callable phrase assembles repeated rows for uniform counts. [Checked copy](copy-checked.md) · [Uniform copy](copy-assembly-rank.md) | Checked copy's dense Int64 positions impose a byte bound that native Bool results can avoid. Uniform copy has the native logical data width on its domain. Unequal counts can collide after padding, and rank may reject empty prototypes or retain a cell descriptor per source item even at zero volume. |
| `mean` D | The mean-specific denominator bills 23 leaves. The addition table and division bring the staged body to 25, and rank on the denominator brings it to 27. [Staged dyadic mean](mean-dyad-bounded.md) | Logical Int64 scan and position lengths fit within the successful Float64 result byte count. The pinned List can double scan capacity beyond signed bytes. Source sequencing, typed rank, allocation and error diagnostics bound the witness. |
| `numpy.average` | The unweighted monad uses the same kernel as `numpy.mean` on their common accepted domain. The weighted dyad has its own contract. [Counterexamples and bills](numpy-average-mean.md) | Empty explicit-axis outputs and bare rank or byte admission differ. Both monads and weighted average D stay in the retained basis. |
| `transpose` | The [callable packed monad](transpose-packed-callable.md) uses the same 16 leaves as the staged form, including a retained NumPy permutation. Independent gather uses 21 for M and 24 for D, plus two for the dyadic rank specification. The dyad handles signed partial-axis controls and duplicates. [Packed trial](transpose-basis-packed.mojj) · [Gather trials](transpose-basis-cells.mojj) · [Typed replay](transpose_basis_cells.mojo) | The NumPy alias alone rejects rank 65 and some legal empty shapes. Staged forms need temporaries and can accept malformed typed storage rejected natively. Rank lifting around the dyadic stages is demonstrated in a typed wrapper. |
| `reverse` / `rotate` | [Leading-axis mirror](reverse-2d.mojj) and [rank-two axis swap](swapaxes-rank2.mojj) are fixed-control witnesses. | General cyclic rotation requires arbitrary signed controls. |

**Why more truth-table cases will not close the Boolean dyads:** On scalar numeric nouns, dyadic `less` always returns a Bool, including when a Float64 comparison is unordered ([comparison kernel](../../../src/mojj/predicates.mojo)). In the Boolean fragment's grammar of scalar literals, projections, and composition with `less`, every subexpression therefore succeeds on scalar numeric inputs. By induction the result cannot raise for `1 nand 2`. Matching public NAND or NOR needs a validation or failure capability outside that fragment. This does not show which leaf must provide it.

**Guarded Boolean dyads.** Native Boolean dyads preserve atom ranks for
`atop`. Whole-noun `of` observes the full vector, and a lift at two atomic
ranks evaluates an invalid scalar against a filled prototype even when the
native dyad has no pairs. The direct witnesses cover result values and
acceptance. [Context counterexamples](square-double.md#boolean-dyads)

**Generated copy indices.** The [count-vector phrase](copy-gather.mojj) uses seven billed meanings for dyadic copy on matched nonnegative integer counts: `plus`, `insert`, `prefix`, `iota`, dyadic `less_equal`, `table`, and dyadic `gather`. For counts `2 0 1`, the cumulative ends are `2 2 3`. At output positions `0 1 2`, the number of ends at or before each position is `0 0 2`. Gathering those indices repeats complete rows, including zero-width rows.

The [typed replay](copy-gather.mojo) checks both the phrase and native `copy` against direct row repetition. It covers all 121 count vectors of lengths 0–4 with entries 0–2, widths 0–2, and Bool, Int64 and Float64 matrices (1,089 cases). It compares shape, dtype and every atom, including signed-zero and NaN bits. Run `pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/copy-gather.mojo` and `DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/copy-gather.mojj`.

Two controls bound the result. Counts `1 0` on three rows discard the third row silently. Counts `_1 2` on two rows select the second. Native copy rejects both. For `n` input rows, `m` output rows and row width `w`, prefix reductions, comparisons and output assembly take O(n² + nm + mw) work, excluding owned source copies. It sums each prefix separately, even when all counts are zero, and materializes an n-by-m comparison table even for zero-width rows. For example, copying a single empty row `Int.MAX` times is representable natively as shape `[Int.MAX, 0]`, but the phrase cannot allocate its output indices. Scalar extension, overflow and allocation limits remain outside this seven-leaf bound.

The earlier [scalar-count phrase](copy-scalar.md) adds monadic tally and dyadic reshape. Reshape repeats a scalar count once per source item before the same gather runs. The native replay matched direct repetition on 975 scalar-count and 2,601 matched-vector cases across three dtypes. Six large empty-shape cases expose allocation limits in the phrase.

**What would close it:** Give each valence its own entry in the coverage ledger. Mark it retained or list the replacement, its leaves and the domain actually checked. For eliminated meanings, verify success vs. failure and exact dtype, shape and atom bits across the public domain; record diagnostic differences separately. Use dtype-aware checks for empty output and bit-aware checks for Float64; matching printed `[]` does not identify a dtype. Distinguish direct-call equivalence from a drop-in replacement under modifiers that inspect operand valence, rank or insertion identity. A monadic witness, a fixed dyadic control, or an alias does not cover a whole word.
