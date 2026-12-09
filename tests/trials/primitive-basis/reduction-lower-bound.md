# Monadic sum and the insertion lower bound

Companion note for the reductions subsection of [PRIMITIVE-BASIS](../../docs/PRIMITIVE-BASIS.md) and the SPUC framework in [shape-lower-bound.md](shape-lower-bound.md). It asks whether monadic `+/` (public `sum`) can be obtained from dyadic `+` and wiring alone, or whether some **insertion / fold** capability is required, and surveys how Mojj implements `+/` today.

**Inventory cross-links**: [`sum`](inventory.md#reductions-and-table-verbs), [`insert`](inventory.md#modifiers-and-composition), [`mean`](inventory.md#reductions-and-table-verbs) / `dot`, [`numpy_sum`](inventory.md#numpy-style-axis-reductions-and-scans), and [Shape vs SPUC](inventory.md#basis-wide-not-a-single-word) (tally uses shape; sum uses fold).

## What monadic `+/` does (witnesses)

Mojj follows J’s insert monad on the leading axis when rank exceeds one ([`Insert`](../../src/mojj/verbs.mojo)). Reference cases in [cases.json](../../tests/reference/cases.json) pin behavior:

| Input | Shape / note | Monadic `+/` |
| --- | --- | --- |
| `1 2 3 4` | rank-1 vector | scalar `10` |
| empty Float64 vector | length `0` | `0` (insert identity of `+`) |
| `i. 2 3` | `2×3` matrix | `3 5 7` (collapse leading axis; column sums) |
| `+/\"1 i. 2 3` | same matrix, rank control | `3 12` (sum within each row) |

Three separable demands appear:

1. **Scalar collapse** — a nonempty rank-1 vector maps to a rank-0 atom, not a same-shaped vector.
2. **Empty identity** — zero atoms still yield `0` without calling dyadic `+` on any pair.
3. **Axis-aware leading collapse** — rank drops by one along axis 0; cell shape and row count come from `dims()`, not from the ravel alone (contrast with tally in [shape-lower-bound.md](shape-lower-bound.md)).

For **total** sum over all atoms, the numeric result *is* determined by dtype and the ravel (commutative associative `+`). SPUC still cannot compute it: the barrier is rank change and unbounded iteration, not ravel blindness.

## How `+/` is implemented in Mojj

There is no separate public word `fold`. Monadic sum is **insertion of `+`**: parse sugar builds `Kind.INSERT` over `Kind.PLUS` ([`_syntax.mojo`](../../src/mojj/_syntax.mojo) `derived` / `dot`), and runtime evaluation is `Insert[Plus].monad`.

### Generic insert path

[`Insert[Op].monad`](../../src/mojj/verbs.mojo):

- **Scalar** — returns a copy.
- **Rank `> 1`** — peels the leading extent, folds each leading slice with repeated `Op.dyad` (row-major cells), returns a noun whose shape is the tail of `y.dims()`. A `0×…` leading axis fills the result with `Op.insert_identity` per cell.
- **Rank-1** — **right-grouped fold**: start from the last atom, walk left applying `Op.dyad`. Empty rank-1 returns `insert_identity`.
- **Float64 fast path** — same traversal order via `float64_dyad` on unboxed values.

Dyadic `+/` is not another fold; it delegates to [`Table[Op]`](../../src/mojj/array_modifiers.mojo) (J insertion table / outer-style pairing). That path is unrelated to monadic sum but shares the `/` modifier.

Each operand verb supplies **`insert_identity`** (for `Plus`, `0` / `0.0` in [verbs.mojo](../../src/mojj/verbs.mojo)). Empty insertion is not the result of any dyadic `+` application.

### Optimizer and native folds

[`_optimizer.mojo`](../../src/mojj/_optimizer.mojo) recognizes `+/`, `(+/ % #)`, `+/ . *`, mapped compositions like `square @ +/`, and lowers some Float64 vector cases to `_reduce_map` / `_suffix_sum` while preserving right-fold semantics and NaN payload rules ([strings.mojo](../../src/mojj/strings.mojo) documents replay to the generic path when optimization would change observables).

Separate from J insert, **NumPy-style** `numpy_sum` uses [`_reduce`](../../src/mojj/numpy_reductions.mojo) over lanes (optional `axis`, `keepdims`). That is another explicit fold implementation, not a Mojj phrase derived from `+/`. Long vectors may use [`_pairwise_sum`](../../src/mojj/_pairwise_sum.mojo) inside axis sums; insert still uses the strict right fold for semantic parity with J.

[`reductions.mojo`](../../src/mojj/reductions.mojo) exposes `SumFold` / `SharedReduce` for fused multi-statistics kernels (e.g. mean via sum and count), again as streaming folds over a view.

**Summary table**

| Layer | Role for `+/` |
| --- | --- |
| Parser | `+/` → `insert(plus)`; `mean` → fork `+/`, `%`, `#` |
| `Insert[Plus]` | Semantic definition: leading-axis fold + rank-1 right fold + empty identity |
| Optimizer | Float64 shortcuts; must match generic fold order |
| `numpy_sum` | Parallel API; axis metadata via `_axis` / `dims` |
| `SumFold` | Implementation reuse, not an alternate public meaning of `sum` |

## SPUC and extensions: why `+` alone is not enough

Reuse the [SPUC definitions](shape-lower-bound.md#shape-preserving-unary-closure-spuc). Dyads, **insert**, reshape, gather, and monadic `shape` remain outside SPUC by construction.

### Corollary A (scalar-output barrier for sum)

> On a rank-1 noun with positive length, monadic `+/` has rank `0`. Every SPUC expression on a rank-1 input has rank `1`.

Same argument as monadic `tally` in [shape-lower-bound.md](shape-lower-bound.md#formal-invariant-ravel-blindness). Elementwise `plus` stays rank-1; composing SPUC monads preserves `dims()`. Therefore **monadic `+/` ∉ SPUC**.

### Corollary B (leading-axis collapse)

> On a `2×3` matrix, monadic `+/` returns shape `[3]`. SPUC maps never change rank on positive-rank inputs.

So matrix `+/` is also outside SPUC. This reads **`dims()`** (leading extent and cell shape) in [`Insert.monad`](../../src/mojj/verbs.mojo), the same metadata family as transpose’s `shape` leaves ([README.md](README.md)), though total sum over all axes only needs the atom list once a fold exists.

### Corollary C (empty vector)

> `+/` on `()` is `0` without invoking dyadic `+`.

A basis that only lists dyadic `+` and wiring has no partial application of `+` to zero operands. The empty case is pinned by **`insert_identity`**, a verb-specific rule bundled with insert, not derivable from dyadic addition tables alone.

### Positive note (ravel-determined value)

Ravel-equivalent layouts agree on **total** sum:

| Noun (six atoms `1…6`) | Monadic `+/` (all axes) |
| --- | --- |
| `1 2 3 4 5 6` | `21` |
| `2 3 reshape …` | `21` |
| `3 2 reshape …` | `21` |

Unlike `tally`, the numeric answer is a function of the ravel for this verb. SPUC ravel blindness therefore does **not** separate `+/` from `tally`; **rank collapse and iteration** do.

### Dyadic-wiring counterexample (bounded depth)

Suppose the only allowed constructions are input nouns, scalar literals, projections, and **dyadic** `+` with shape agreement (no `/`, no monads, no reshape).

- Each dyadic `+` consumes one nesting level in Mojj’s AST ([16-level cap](../../src/mojj/_syntax.mojo)).
- Summing `n` atoms with a binary tree needs depth `Θ(log n)` in the best case, but even a left-associated chain `(((a₀+a₁)+a₂)+…)` requires depth `n−1`.

For `n` larger than the expression budget, no such phrase exists. Variable-length vectors are the normal case for `+/`, so **dyadic `+` with finite syntax depth cannot implement monadic `+/`**.

*Counterexample instance:* length-20 integer vector — no dyad-only phrase of depth ≤ 16 can denote the sum without insert or another unbounded fold primitive.

## Can `+/` work without an “explicit fold primitive”?

**Clarify “fold primitive”.** Mojj does not export a word named `fold`. The fold is the **`/` insert modifier** (`Insert[Op]`), counted as combinator `insert` in primitive-basis leaf accounting ([README.md](README.md) often omits it when `/` is syntax on a billed verb, as in `times insert outShape`).

| Reading | Verdict |
| --- | --- |
| Derive monadic `+/` from dyadic `+` using only SPUC + wiring | **No** — Corollaries A–C. |
| Derive monadic `+/` from dyadic `+` with bounded expression depth | **No** — depth counterexample. |
| Treat `insert` (`/`) as primitive, with `+` as the inserted dyad | **Yes** — this is the current design; inventory marks `sum` as **derived** from that pair. |
| Replace insert with a single native `numpy_sum` and delete `+/` | **Possible API**, but you still ship an explicit fold; you only move it out of the J-derived surface. |
| Express fold via `gather` + `reshape` + elementwise maps | **Insufficient** — maps stay SPUC; collapsing to a scalar still requires insertion or an equivalent loop primitive. |

**Sufficiency (current stack).** Dyadic `+` plus insert (`/`) plus per-verb `insert_identity` implements J monadic `+/`, dyadic `+/` tables, `mean` as `(+/ % #)`, and `dot` as `+/ . *` ([PROJECT-GOAL.md](../../docs/PROJECT-GOAL.md)). Rank-local sums add the **`rank`** modifier (`+/\"1`) — a separate axis-selection mechanism, not a substitute for insert.

**Relation to [shape-lower-bound.md](shape-lower-bound.md).** Shape observation is **one** way to escape SPUC for **tally**. Insertion is **the** documented escape for **sum**: it changes rank and aggregates along an axis without requiring monadic `shape` on rank-1 vectors. Multi-rank `+/` still **uses** shape internally (`dims`, leading extent). Transpose trials use monadic `times insert` on shape vectors to size site grids — insertion as **product fold over extents**, not addition.

## Relation to inventory and trials

- `sum` — **derived** as `+/`; reference-matched in [cases.json](../../tests/reference/cases.json).
- `insert` — **trial-linked** via [transpose.mojj](transpose.mojj) (`iota times insert outShape`).
- `tally` / `shape` — **trial-linked** via [tally.mojj](tally.mojj) and [shape-lower-bound.md](shape-lower-bound.md); orthogonal lower bound (metadata vs fold).
- `numpy_sum` — **native-only** fold with optional `axis`; not yet tied to a primitive-basis minimality proof separate from `+/`.

No checked-in `*.mojj` re-derives monadic `+/` from a smaller leaf set (unlike `tally` from `shape`). That matches the expectation that **insert is not eliminable** on the J-style surface.

## Suggested next checks

- Formalize a **finite-depth dyad closure** (scalar dyads + projections only) and verify the insert lower bound with a small enumerator, analogous to [boolean.py](boolean.py).
- Bound whether `mean`’s fork can drop `+/` in favor of `numpy_mean` without changing empty-vector semantics (NaN vs J).
- Clarify leaf accounting when `/` appears only as syntax on `times` or `plus` versus a standalone counted `insert` combinator.
- Add a native check that Corollary A holds for the same shaped layouts as [shape.mojo](shape.mojo), with `+/` replacing `tally`.