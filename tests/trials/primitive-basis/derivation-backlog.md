# Gather–shape derivation backlog

Candidates from [inventory.md](inventory.md) that are still **native-only** (or API-only in phrases) but plausibly expressible as `outShape reshape sourceFlat gather ravel source`, as compositions of such trials, or as `reverse of shape` plus watershed indexing. **`numpy_permutations`** and **`numpy_flip`** exports are prioritized.

| # | Word | Status | Feasibility / next step |
| --- | --- | --- | --- |
| 1 | `numpy_transpose` (rank-2, reverse all axes) | [transpose.mojj](transpose.mojj) | **Proven** on 2×3 and empty 2×0 / 0×2; matches `\|:` and monadic native `numpy_transpose`. |
| 2 | `numpy_transpose` (rank-3, reverse all axes) | [transpose-rank3.mojj](transpose-rank3.mojj) | **Proven** on 2×2×2; peel trailing width then middle/leading coordinates. Exhaust: [transpose-rank3.mojo](transpose-rank3.mojo). |
| 3 | `numpy_fliplr` | [fliplr.mojj](fliplr.mojj) | **Proven** rank-2 axis-1 reverse; flat index `outRow * width + (width - 1 - outCol)`. |
| 4 | `numpy_flipud` | [flipud.mojj](flipud.mojj) | **Proven** rank-2 axis-0 reverse; `(outHeight - 1 - outRow) * width + outCol` via `rowPart`. Exhaust: [flipud.mojo](flipud.mojo). |
| 5 | `numpy_flip` (all axes, ranks 2 and 3) | [flip-rank2-all.mojj](flip-rank2-all.mojj), [flip-rank2-compose.mojj](flip-rank2-compose.mojj), [flip-rank3.mojj](flip-rank3.mojj) | **Rank 2:** gather map and `numpy_flipud numpy_fliplr` match on 2×3 and empty 2×0 / 0×2. **Rank 3:** `shape reshape (reverse of ravel)` matches on 2×2×2, 2×1×3, and empty 2×0×3. |
| 6 | `numpy_swapaxes` | [swapaxes-rank2.mojj](swapaxes-rank2.mojj), [swapaxes-rank2-compose.mojj](swapaxes-rank2-compose.mojj) | **Rank-2 `(0,1)` witness:** `1 0 bind transpose` sets the output axis order explicitly. It matches `0 bind transpose`, monadic `numpy_transpose`, and the gather using `col + row * width` indices on rectangular, singleton, and empty matrices. `numpy_swapaxes` is typed-only. **Rank-3+:** swapping axes 0 and 1 leaves the later axes in place; it is no longer a full transpose. |
| 7 | `numpy_moveaxis` | [moveaxis-rank2.mojj](moveaxis-rank2.mojj), [swapaxes-rank2.mojj](swapaxes-rank2.mojj) | **Proven (rank-2 swap):** `moveAxis is (axisOrder of left) transpose right` with `axisOrder is (rotate bind 0 1) of (tail minus head)` — mirrors typed `numpy_moveaxis` semantics for axes `0`↔`1` without calling the export. Parser still rejects the `numpy_moveaxis` word in phrases. Higher ranks, signed axes, and invalid controls remain open. |
| 8 | `numpy_transpose` (`axes` list) | stub | **Open:** arbitrary permutations beyond full reverse. Rank-3 classes such as `(1,0,2)` need a dedicated watershed peel or a bound table of `outShape` + index templates. |
| 9 | `numpy_flip` (one signed axis, rank≥3) | stub | **Harder than rank-2:** mirror one coordinate inside a multi-axis site grid; native may gather or swap in place ([numpy_flip.mojo](../../src/mojj/numpy_flip.mojo)). Expect extra `floor`/`residue`/`head behead` peels per untouched trailing axis. |
| 10 | `rot90` (NumPy; not a public Mojj word) | [rot90.mojj](rot90.mojj) | **Proven k=1 (CCW) on rank-2 via composition:** `numpy_transpose numpy_fliplr` (matches `numpy.rot90` on tested shapes). `k>1` repeats composition; not a single gather map. |

Mirroring every coordinate of a nonempty row-major array sends flat index `i` to `n - 1 - i`, where `n` is the atom count. The rank-3 flip-all phrase therefore ravels, reverses, and restores the original shape. It uses four leaves (`shape`, `reshape`, `reverse`, `ravel`) and fits the parser's 64-node limit.

## Related gather–shape targets (inventory `native-only`, lower priority)

| Word | Feasibility |
| --- | --- |
| `transpose` / `\|:` (J) | Same trials as `numpy_transpose` where semantics align; [transpose.mojj](transpose.mojj) already contrasts both. |
| `reverse` (J monad) | **Proven** 1-D mirror — [reverse-1d.mojj](reverse-1d.mojj). **Rank-2** leading-axis mirror (not `numpy_flip`) — [reverse-2d.mojj](reverse-2d.mojj); matches `reverse` and `\|.` on 2×3 and empty shapes. |
| `numpy_take` | **Proven** flat gather — [reindex.mojo](reindex.mojo). |
| `numpy_take_along_axis` | **Stub:** lane-wise gather along one axis; index shape must follow NumPy broadcasting along the gather axis. |
| `diagonal` (J monad) | **Stub:** rank-2 main diagonal is stride-`width+1` on the raveled vector; rank>2 needs leading-axis walk, not axis-reverse. |

## Selection rationale

Ten rows cover the **NumPy permutation + flip** surface from inventory (`numpy_transpose`, `numpy_swapaxes`, `numpy_moveaxis`, `numpy_flip`, `numpy_flipud`, `numpy_fliplr`) plus **`rot90`** as the usual composition benchmark. The rank-2 swap witness covers both move directions and both same-axis identities without calling the typed `numpy_moveaxis` export. General moves, gather-based derivations for explicit NumPy transpose orders, and rank≥3 single-axis flip remain open.

## Open inventory topics

The two `open` rows in the [basis-wide inventory](inventory.md#basis-wide-not-a-single-word) remain open for different reasons: one lacks a whole-language bound; the other lacks coverage of both valences against a common leaf set.

### Whole-language primitive basis

[The basis study](../../../docs/PRIMITIVE-BASIS.md) bounds fragments under different assumptions. [Shape vs SPUC](shape-lower-bound.md) shows that shape-preserving unary wiring cannot express monadic `tally`, not that `shape` is indispensable. [The reduction note](reduction-lower-bound.md) examines a different restriction: finite wiring over dyadic `plus`. That restriction does not rule out replacing `insert` with another operation that aggregates a variable number of items.

Three gaps keep these results from establishing a whole-language basis:

- **Shared leaves:** The thirteen-leaf [rank-two transpose phrase](transpose.mojj) and the four-leaf [monadic tally phrase](tally.mojj) both bill monadic `shape`. They use sixteen distinct billed leaves together, not seventeen. The union still contains `iota` and monadic `reverse`, and neither trial derives the dyad of its target.
- **Generated controls:** [The reindex sweep](reindex.mojo) verifies atom motion with a valid index tensor and dense round trips in host code; it does not supply a phrase for generating indices or packing and unpacking nouns. The [scan-based `iota` witness](iota-open.md) trades `iota` for other leaves and accepts nonnegative extents, but does not match signed controls. The [rank-four permutation witness](transpose-nd-algorithm.md) has a mixed-radix loop in Mojo, not a rank-generic phrase.
- **Scope:** [The `matmul` note](matmul-open.md) distinguishes a phrase-visible dyad with backend-dependent bits from typed-only provider APIs. A phrase-only census can exclude the latter as host operations. It still has to say whether `matmul` is retained as a leaf or excluded from the target domain.

Start with a phrase-only ledger: split `MD` rows into separate targets, expand syntax sugar, and check the modifier list against [SYNTAX](../../../docs/SYNTAX.md#parsing-and-modifiers). For example, `dot` expands to `+/ . *`, so a candidate that relies on `dot` must account for the `.` conjunction even though it has no standalone inventory row. Retaining every phrase meaning is a baseline, not evidence that any leaf is necessary.

The [take-versus-gather witness](take-vs-gather.mojj) gives a concrete candidate choice. On its 2-by-3 transpose sample, replacing `gather` and `ravel` with `numpy_take` gives twelve leaves. Sharing monadic `shape` with `tally` then gives fifteen for those two constructions on their tested inputs. That does not improve the whole-language count if other replacements still need both `gather` and `ravel`, or if the ledger has no replacement for their own public meanings. The witness also does not test the take-based variant on empty transpose inputs. Compare candidate sets only after expanding *all* replacements and taking their union.

**What would close it:** Fix the targets and the allowed leaves under the [counting and equivalence rules](../../../docs/PRIMITIVE-BASIS-COUNTING.md). Searching subsets of existing phrase meanings and admitting new kernels are different minimization problems. For each target, record a retained leaf, free wiring, or a runnable replacement whose dependencies expand to the same candidate set. Keep actual arguments separate from billed literals; a precomputed index tensor is only free when the target itself takes that tensor. This gives a sufficient basis once every in-scope target is covered. To call it inclusion-minimal, show that dropping any member loses a target; to call it minimum-cardinality, rule out every smaller allowed set. The current fragment bounds prove neither.

### Ambivalent public verbs

`MD` lists two meanings under one spelling. `trial-linked` says a trial exists; it does not say both meanings can be eliminated from a common leaf set.

| Word | What the trials show | What still needs to be accounted for |
| --- | --- | --- |
| `square`, `double` | [Arithmetic](arithmetic.mojj) compares `times reflex` and `plus reflex` with the monads on successful scalars. [Boolean](boolean.mojj) covers dyadic NAND and NOR truth functions on known bits; its NOR construction uses NAND. | Integer overflow raises in the reflex forms too, but names `multiplication` or `addition` instead of `square` or `double`. For the dyads, `1 square 2` raises while `1 nandFromOrder 2` returns `False`. A replacement must validate numeric bits where atoms are paired, accept floats within tolerance of one, and produce Bool results with scalar extension and shape agreement. It must not reject `3 square (0 reshape 2)`: there are no pairs to validate, and the result is an empty Bool vector. If replacing the verb under `insert`, also check that empty insertion raises ([predicate tests](../../test_predicates.mojo)). |
| `tally` | [The tally trial](tally.mojj) shows the monadic leading count, including `2 0` versus `0 2`. | The [native dyad](../../../src/mojj/verbs.mojo) delegates to `Copy`; `copy` is [an alias](../../../src/mojj/_syntax.mojo), not a replacement. A gather derivation must generate repeated leading indices from scalar or vector counts, handle scalar sources, and reproduce near-integer count conversion, count/length errors, overflow, and source dtype and cell shape when the result is empty ([copy rules](../../../src/mojj/arrays.mojo), [array tests](../../test_arrays.mojo)). |
| `match` | [The scalar trial](scalar-derivations.mojj) compares dyadic `match` with scalar `equal`; monadic `match` is `halve`. | `1 2 match 1 4` returns scalar `False`, while `1 2 equal 1 4` returns a Bool vector. A replacement needs whole-noun shape checks and the native comparison rules, including mixed dtypes, empties and NaNs ([predicate tests](../../test_predicates.mojo)). |
| `reverse`, `transpose` | [Reverse](reverse-2d.mojj) mirrors the leading axis; the [transpose trials](transpose.mojj) cover full axis reversal at fixed ranks. | The dyads take controls: rotation shifts axes cyclically, and J transpose moves the listed axes to the end. [Rank-two swap](swapaxes-rank2.mojj) checks both a bound scalar and a bound list, but both encode the same permutation. It does not derive arbitrary lists, signed axes, or rejection of duplicates and out-of-range controls. |

**Why more truth-table cases will not close the Boolean dyads:** On scalar numeric nouns, dyadic `less` always returns a Bool, including when a Float64 comparison is unordered ([comparison kernel](../../../src/mojj/predicates.mojo)). In the Boolean fragment's grammar of scalar literals, projections, and composition with `less`, every subexpression therefore succeeds on scalar numeric inputs. By induction the result cannot raise for `1 square 2`. Matching public NAND or NOR needs a validation or failure capability outside that fragment. This does not show which leaf must provide it.

**Guarded Boolean dyads:** `complement of and` and `complement of or` negate already validated Bool results, but keep dyadic `and` and `or` in the candidate set. Direct-call spot checks matched dyadic `square` on `1.000000000000001` and `1`, and dyadic `double` on the four known bit pairs. `bin/mojj run -` spot checks distinguish the following cases:

- With `nandViaAnd is complement of and`, `1 0 (shape atop square) 1 1` prints `shape [2, 0] []`, but `1 0 (shape atop nandViaAnd) 1 1` prints `[2]`. [`of`](../../../src/mojj/verbs.mojo) reports whole-noun ranks, so `shape` observes the whole vector instead of each scalar.
- Switching to `nandAtRank is complement atop and` preserves atom ranks but changes a direct call: with `emptyVec is 0 reshape 2`, `3 square emptyVec` prints `[]` and `3 nandAtRank emptyVec` raises `Boolean operation requires values of 0 or 1`. [`rank_dyad`](../../../src/mojj/array_modifiers.mojo) evaluates a prototype cell on an empty frame, exposing the scalar `3` to validation when the native dyad has no pair to validate.
- `square insert emptyVec` and `nandViaAnd insert emptyVec` both raise. The native diagnostic is `nand has no empty insertion identity`; the replacement says `Insert identity is unsupported for this verb`. This is a diagnostic difference only.

**Generated copy indices:** For counts `2 0 1` applied to a three-row source, take cumulative counts `[2, 2, 3]`, the exclusive end of each run. Map each output site `t` to the number of ends `<= t`, giving `[0, 0, 2]`, then gather those rows directly. This is a formula for the index map, not a phrase witness. Generating the map is only part of the task: `2 0 1 tally (3 0 reshape 2)` prints `shape [3, 0] []`, but `9223372036854775807 tally (2 0 reshape 2)` raises `copy result exceeds Int64 range`. A rewrite cannot skip count checks just because there's no data to move, and a gather implementation that materializes a positive-length index vector for a zero-width result also needs to account for that temporary allocation.

**What would close it:** Give each valence its own entry in the coverage ledger. Mark it retained or list the replacement, its leaves and the domain actually checked. For eliminated meanings, verify success vs. failure and exact dtype, shape and atom bits across the public domain; record diagnostic differences separately. Use dtype-aware checks for empty output and bit-aware checks for Float64; matching printed `[]` does not identify a dtype. Distinguish direct-call equivalence from a drop-in replacement under modifiers that inspect operand valence, rank or insertion identity. A monadic witness, a fixed dyadic control, or an alias does not cover a whole word.