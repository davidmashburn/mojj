# Shape observation and the tally lower bound

Companion note for the array subsection of [PRIMITIVE-BASIS](../../docs/PRIMITIVE-BASIS.md). It separates three questions the main doc keeps apart: whether monadic `tally` needs machinery outside shape-preserving unary maps, whether **monadic `shape`** is the only way to get that machinery, and whether **shape** must appear in a counted primitive basis.

**Inventory cross-links** (status and trials): [`shape`](inventory.md#shape-and-construction), [`tally`](inventory.md#reductions-and-table-verbs), [`sum`](inventory.md#reductions-and-table-verbs) / axis reductions, [`gather`](inventory.md#indexing-slice-reorder-j-array) / [`reshape`](inventory.md#shape-and-construction), and the basis-wide [Shape vs SPUC](inventory.md#basis-wide-not-a-single-word) row.

## Witnesses that share a ravel but disagree on leading count

Monadic `tally` reads the leading axis length when rank exceeds one, and the atom count otherwise ([`Tally`](../../src/mojj/verbs.mojo)). Two nouns can carry the same atoms in row-major order yet differ in rank and leading count:

| Noun (same six atoms) | Shape | Monadic `tally` |
| --- | --- | --- |
| `1 2 3 4 5 6` | `[6]` | `6` |
| `2 3 reshape …` | `[2, 3]` | `2` |
| `3 2 reshape …` | `[3, 2]` | `3` |
| `1 1 6 reshape …` | `[1, 1, 6]` | `1` |

A length-three vector and a 2-by-3 matrix cannot be ravel-equivalent; the classic leading-count contrast for **fixed atoms** uses layouts with the same six values, as in [shape.mojo](shape.mojo). Separately, `4 5 6` as a vector (`tally` 3) and `2 0 reshape 1` (two leading rows, zero atoms) show that leading count is not total atom count ([tally.mojj](tally.mojj)).

The runnable derivation `head of (append bind 1) of shape` reproduces this behavior once monadic `shape` is available ([tally.mojj](tally.mojj)). The open basis question is what **minimum capability** is required when `shape` itself is not yet licensed.

## Shape-preserving unary closure (SPUC)

Fix the Mojj noun model: rank, dtype, dimensions, and a row-major atom sequence. Call two nouns **ravel-equivalent** when they have the same dtype and the same atom sequence (equal length, pairwise equal atoms).

**Definition (SPUC seed verbs).** A monad is a seed SPUC verb when, on every array input `y` with more than one axis, it applies one atom kernel to each cell and sets the result shape to `y.dims()`. Implemented seeds include:

- Numeric monads wired through `_monad_shape` and `_map_float64_vector` in [verbs.mojo](../../src/mojj/verbs.mojo) (`plus`, `minus`, `times`, `divide`, `square`, `double`, `complement`, and similar).
- Float64 kernels lifted by [`_UnaryWord`](../../src/mojj/_unary_word.mojo) (the `numpy_*` and `scipy_special_*` shape-preserving unary words listed in [SYNTAX](../../docs/SYNTAX.md)).
- `numpy.logical_not` and the other elementwise predicate maps that call `out.set_shape(y.dims())` in [numpy_predicates.mojo](../../src/mojj/numpy_predicates.mojo).

**Definition (SPUC expressions).** An expression is in SPUC when it is:

1. an input noun;
2. an atom literal of the same dtype;
3. `left` or `right` when rank permits; or
4. a monadic composition `F of G` (or `Atop[F, G]` on cells) where `F` and `G` are seed SPUC verbs or SPUC expressions.

Dyads, reshape, gather, reductions, and monadic `shape` are **outside** SPUC by construction.

### Formal invariant (ravel blindness)

> **SPUC ravel invariant.** Let `A` and `B` be ravel-equivalent nouns on which a SPUC monadic expression `E` is defined. Then `E(A)` and `E(B)` are ravel-equivalent.

*Proof sketch.* Induction on the SPUC grammar. Literals and projections return scalars or copy input shape without reading dimensions beyond what rank already fixes for scalars. Each seed SPUC monad maps atoms independently and restores `source.dims()`, so ravel-equivalence of inputs implies ravel-equivalence of outputs. Composition applies the induction hypothesis twice. ∎

### Corollaries used in PRIMITIVE-BASIS

1. **Rank is not observable in the atom stream.** SPUC maps cannot send the witnesses above to different ravel results. Any operation that depends on leading axis length while atoms stay fixed needs a capability outside SPUC.
2. **Scalar-output barrier.** SPUC preserves rank on positive-rank inputs (each step restores `dims()`), so it cannot implement monadic `tally` on a three-item vector, which must return a scalar atom.
3. **`tally` separates SPUC from the full basis.** The witness table shows monadic `tally` is not a function of the ravel alone; SPUC is ravel-blind, so `tally` ∉ SPUC.

Native enumeration of the invariant on small shapes: [shape.mojo](shape.mojo).

## Is shape observation *necessary*?

**Necessary for what?** Three readings:

| Reading | Verdict |
| --- | --- |
| SPUC alone cannot implement monadic `tally` on arrays | **Yes** — ravel blindness + rank preservation. |
| Monadic `shape` is the *only* public word that exposes metadata | **No** — axis-sensitive reductions, structural reindexing (`gather`, `reshape`, `iota`), and insertion words also break SPUC; see [inventory.md](inventory.md) (`sum`, `insert`, `gather`, …). |
| A counted basis must include the leaf `shape` | **Open** — [transpose.mojj](transpose.mojj) already bills `shape` in a thirteen-leaf rank-2 transpose; shorter phrases might trade it for other shape-carrying leaves. |

**Sufficiency.** Shape observation is enough for the tally route documented in PRIMITIVE-BASIS: monadic `shape`, dyadic `append` with `bind 1`, and `head`. Those trials are `trial-linked` for `shape`, `append`, and `head` in the inventory.

**Alternatives that still escape SPUC** (not yet minimal derivations):

- **Leading-axis reduction** — e.g. a fork that counts along axis 0 needs `insert`/`sum` rank machinery, not merely elementwise maps.
- **Atom motion** — [reindex.mojo](reindex.mojo) shows `gather` can reproduce arbitrary small index maps; output shape comes from the control noun, so rank can change without monadic `shape` on the source.
- **Dense unpack** — [reindex.mojo](reindex.mojo) round-trips dtype, dimensions, and atoms; dimensions are information any lossless basis must expose somehow ([PRIMITIVE-BASIS](../../docs/PRIMITIVE-BASIS.md) dense-noun section).

So the precise claim for the main doc is: **any basis that only adds SPUC verbs to wiring still lacks tally**; **shape observation is one sufficient, already-derived repair**, not the only conceivable route outside SPUC.

## Relation to transpose and inventory status

Rank-2 transpose trials treat monadic `shape` as a billed leaf because axis lengths enter the watershed index (`tail shape source`, `reverse of shape`, and variants in [README.md](README.md)). That use reads **dimensions**, not merely atom values. The inventory marks `shape` as `trial-linked` and `tally` as `trial-linked` via [tally.mojj](tally.mojj); `numpy.count_nonzero` and friends remain `native-only` reductions that also break SPUC but are not yet tied to a primitive-basis minimality proof.

## Suggested next checks

- Bound whether a basis without monadic `shape` can still derive leading-axis count using only `gather`/`reshape`/`iota` on bounded ranks.
- Clarify whether J monads with `monad_rank == ATOM_RANK` but scalar-only public behavior (e.g. some comparison monads) belong in SPUC seeds for basis counting.
- Add a phrase trial for leading-axis count via reduction if a shorter leaf set than `shape` + `append` + `head` is found.