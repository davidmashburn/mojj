# Monadic sum and the insertion lower bound

Companion note for the reductions subsection of [PRIMITIVE-BASIS](../../../docs/PRIMITIVE-BASIS.md) and the SPUC framework in [shape-lower-bound.md](shape-lower-bound.md). It asks whether monadic `+/` (public `sum`) can be obtained from dyadic `+` and wiring alone, or whether some **insertion / fold** capability is required, and surveys how Mojj implements `+/` today.

**Inventory cross-links**: [`sum`](inventory.md#reductions-and-table-verbs), [`insert`](inventory.md#modifiers-and-composition), [`mean`](inventory.md#reductions-and-table-verbs) / `dot`, [`numpy.sum`](inventory.md#numpy-style-axis-reductions-and-scans), and [Shape vs SPUC](inventory.md#basis-wide-not-a-single-word) (tally uses shape; sum uses fold).

## What monadic `+/` does (witnesses)

Mojj follows J’s insert monad on the leading axis when rank exceeds one ([`Insert`](../../../src/mojj/verbs.mojo)). Reference cases in [cases.json](../../reference/cases.json) pin behavior:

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

For the **mathematical total** over all atoms, exact-integer addition is associative and the result is determined by the ravel. This is not native multi-rank `+/`, which folds only the leading axis. Native Int addition is checked (intermediate overflow raises), and Float64 addition is not associative; neither permits arbitrary regrouping. A specified right fold of the ravel is ravel-determined, but repeated leading-axis folds can group the atoms differently.

## How `+/` is implemented in Mojj

There is no separate public word `fold`. Monadic sum is **insertion of `+`**: parse sugar builds `Kind.INSERT` over `Kind.PLUS` ([`_syntax.mojo`](../../../src/mojj/_syntax.mojo) `derived` / `dot`), and runtime evaluation is `Insert[Plus].monad`.

### Generic insert path

[`Insert[Op].monad`](../../../src/mojj/verbs.mojo):

- **Scalar** — returns a copy.
- **Rank `> 1`** — peels the leading extent, folds each leading slice with repeated `Op.dyad` (row-major cells), returns a noun whose shape is the tail of `y.dims()`. A `0×…` leading axis fills the result with `Op.insert_identity` per cell.
- **Rank-1** — **right-grouped fold**: start from the last atom, walk left applying `Op.dyad`. Empty rank-1 returns `insert_identity`.
- **Float64 fast path** — same traversal order via `float64_dyad` on unboxed values.

Dyadic `+/` is not another fold; it delegates to [`Table[Op]`](../../../src/mojj/array_modifiers.mojo) (J insertion table / outer-style pairing). That path is unrelated to monadic sum but shares the `/` modifier.

Each operand verb supplies **`insert_identity`** (for `Plus`, `0` / `0.0` in [verbs.mojo](../../../src/mojj/verbs.mojo)). Empty insertion is not the result of any dyadic `+` application.

### Optimizer and native folds

[`_optimizer.mojo`](../../../src/mojj/_optimizer.mojo) recognizes `+/`, `(+/ % #)`, `+/ . *`, mapped compositions like `square @ +/`, and lowers some Float64 vector cases to `_reduce_map` / `_suffix_sum` while preserving right-fold semantics and NaN payload rules ([strings.mojo](../../../src/mojj/strings.mojo) documents replay to the generic path when optimization would change observables).

Separate from J insert, **NumPy-style** `numpy.sum` uses [`_reduce`](../../../src/mojj/numpy_reductions.mojo) over lanes (optional `axis`, `keepdims`). That is another explicit fold implementation, not a Mojj phrase derived from `+/`. Long vectors may use [`_pairwise_sum`](../../../src/mojj/_pairwise_sum.mojo) inside axis sums; insert still uses the strict right fold for semantic parity with J.

[`reductions.mojo`](../../../src/mojj/reductions.mojo) exposes `SumFold` / `SharedReduce` for fused multi-statistics kernels (e.g. mean via sum and count), again as streaming folds over a view.

**Summary table**

| Layer | Role for `+/` |
| --- | --- |
| Parser | `+/` → `insert(plus)`; `mean` → fork `+/`, `%`, `#` |
| `Insert[Plus]` | Semantic definition: leading-axis fold + rank-1 right fold + empty identity |
| Optimizer | Float64 shortcuts; must match generic fold order |
| `numpy.sum` | Parallel API; axis metadata via `_axis` / `dims` |
| `SumFold` | Implementation reuse, not an alternate public meaning of `sum` |

## SPUC and extensions: why `+` alone is not enough

Reuse the [SPUC definitions](shape-lower-bound.md#shape-preserving-unary-closure-spuc). Dyads, **insert**, reshape, gather, and monadic `shape` remain outside SPUC by construction.

### Corollary A (scalar-output barrier for sum)

> On a rank-1 noun with positive length, monadic `+/` has rank `0`. Input-dependent compositions of shape-preserving elementwise maps retain rank `1`.

Same argument as monadic `tally` in [shape-lower-bound.md](shape-lower-bound.md#formal-invariant-ravel-blindness), with a qualification to that note's scalar-output corollary: its grammar also admits scalar literals. Constants can return rank `0`, but cannot implement sum across varying inputs (e.g. `[1,1,1]` sums to `3`, `[3,-1,4]` to `6`). Input-dependent elementwise maps preserve `dims()`. With these two cases distinguished, **monadic `+/` ∉ SPUC**. Whole-argument selectors (`left`/`right`) do not extract scalar atoms from a vector; atom projections would be an additional capability.

### Corollary B (leading-axis collapse)

> On a `2×3` matrix, monadic `+/` returns shape `[3]`. Input-dependent SPUC maps never change rank on positive-rank inputs.

So matrix `+/` is also outside SPUC. This reads **`dims()`** (leading extent and cell shape) in [`Insert.monad`](../../../src/mojj/verbs.mojo), the same metadata family as transpose’s `shape` leaves ([README.md](README.md)), though total sum over all axes only needs the atom list once a fold exists.

### Corollary C (empty vector)

> `+/` on `()` is `0` without invoking dyadic `+`.

A binary gate cannot be applied to zero operands. Native insert supplies **`insert_identity`**, a verb-specific rule. If scalar literal `0` is licensed, a constant expression already matches this one empty-vector case; it does not implement sum on varying nonempty inputs. Thus the empty witness alone is not a lower bound for a grammar containing zero. Empty layouts also differ: `[0,3]` yields three zeros, whereas `[2,0]` yields an empty vector. Shape and dtype are part of this contract.

### All-axis mathematics versus native leading-axis `+/`

These ravel-equivalent layouts agree on the **exact mathematical total**, but disagree on native `+/`:

| Input shape, six Int atoms `1…6` | Mathematical all-axis total | Native `+/`: shape; atoms |
| --- | --- | --- |
| `[6]` | `21` | `[]`; `21` |
| `[2,3]` | `21` | `[3]`; `5 7 9` |
| `[3,2]` | `21` | `[2]`; `9 12` |
| `[1,1,6]` | `21` | `[1,6]`; `1 2 3 4 5 6` |

Native multi-rank `+/` therefore also violates SPUC ravel blindness. Only the specified all-axis/raveled operation is ravel-determined. In Float64, `[1,1e16,-1e16,1]` right-folds to `1`; the same ravel shaped `[2,2]` yields `[-1e16,1e16]`, whose next `+/` is `0`. These are distinct operations, not interchangeable all-axis implementations.

### Dyadic-wiring counterexample (bounded depth)

Fix a vector input of known length and this grammar: whole input noun, scalar literals `0` and `1`, optionally **fixed scalar atom projections**, and **dyadic** `+` with shape agreement. No `/`, loops, data-dependent selection, reshape, or other gates. Distinguish two cases:

- **No atom projections.** Combining copies of the same vector and scalar literals with elementwise `+` retains its shape. Scalar branches contain only constants. Adding more binary gates cannot aggregate different positions into a scalar. Mojj's prefix shape agreement, including scalar extension, is not a fold.
- **Atom projections available.** A scalar binary tree of gate depth `d` can depend on at most `2^d` distinct atoms. Terminals have depth `0`; a gate has depth `1 + max(child depths)`. Reuse/DAG sharing does not raise that fan-in bound. In exact arithmetic a fixed `n`-atom sum is constructible at depth `ceil(log2 n)`; a chain instead has depth `n−1`.

For a fixed budget `d`, choose `n > 2^d` independent atoms: some atom cannot influence the output. Vary that atom between `0` and `1` to distinguish the target sums without overflow or rounding. This is the binary fan-in argument for arbitrary input length, not a conclusion from a failed finite search. Keeping literal fixed indices also prevents one expression from handling every length; permitting a family of trees with growing depth is a different contract. For native **strict right-fold** semantics, even a shallower balanced fixed-length tree need not be equivalent: checked overflow and floating-point order are observable.

**Correction:** length `20` is not a depth-16 counterexample: a projected mathematical sum fits depth `5`. Under the stated tree budget, `65537 > 2^16` atoms exceed fan-in at depth `16`. These are abstract gate depths, not a claim that the generated trees are accepted Mojj phrases. The parser's [16 nesting levels and 64 AST-node cap](../../../src/mojj/_syntax.mojo) constrain word syntax separately; the enumerator does not exercise those parser limits or derive a smallest whole-language basis.

[dyadic-wiring.py](dyadic-wiring.py) exhausts this grammar's denotations for lengths `3`, `4`, `5` through depths `2`, `2`, `3`. Each lane is an affine coefficient tuple over exact integers, with shape retained. It checks independent scalar-closure counts (`5/15/70`, `6/21/126`, `7/28/210/3003`), first sum depths (`2/2/3`), and the no-projection scalar-constant invariant. `[1,1,1]` versus `[3,-1,4]` discriminates a real sum from three copies of the first atom. Empty scalar zero is reachable with literal `0`, and unreachable with no scalar terminals or only literal `1`. A separate construction makes the fixed-20 depth-5 witness; it does not enumerate depth 16.

The coefficient quotient deliberately forgets grouping: it is **not** an equivalence checker for checked Int or Float64. The enumerated trees have at most eight leaves, so inputs in `[-7,7]` and literals `0/1` cannot overflow native Int. [sum.mojo](sum.mojo) checks representative native trees in that safe domain and separately demonstrates where coefficient equality fails to preserve native semantics.

## Can `+/` work without an “explicit fold primitive”?

Mojj spells the fold as the `/` insert modifier (`Insert[Op]`). The [counting rules](../../../docs/PRIMITIVE-BASIS-COUNTING.md#modifiers) bill `insert` once per phrase, separately from the verb it modifies. Thus `+/` bills both `plus` and `insert`, and `times insert outShape` bills both `times` and `insert`.

| Reading | Verdict |
| --- | --- |
| Derive monadic `+/` from elementwise maps, dyadic `+`, scalar literals and whole-argument wiring | **No** — shape-preserving input-dependent branches or scalar constants. |
| Derive arbitrary-length monadic `+/` with atom projections and fixed binary gate depth | **No** — binary fan-in bound; fixed-length sums are a different question. |
| Treat `insert` (`/`) as primitive, with `+` as the inserted dyad | **Yes** — this is the current design; inventory marks `sum` as **derived** from that pair. |
| Replace insert with a single native `numpy.sum` and delete `+/` | **Possible API**, but you still ship an explicit fold; you only move it out of the J-derived surface. |
| Express fold via unrestricted `gather` + `reshape` + elementwise maps | **Not settled here** — gather/reshape are outside SPUC and can expose atoms/change rank. The bound above applies only to the stated fixed-projection/binary-gate grammar. |

**Sufficiency (current stack).** Dyadic `+` plus insert (`/`) plus per-verb `insert_identity` implements monadic `+/`; the dyadic `/` meaning additionally uses table pairing. `mean` as `(+/ % #)` also needs division, tally and the fork, while `dot` as `+/ . *` needs multiplication and inner-product composition ([PROJECT-GOAL.md](../../../docs/PROJECT-GOAL.md)). Rank-local sums add the **`rank`** modifier (`+/\"1`) — a separate axis-selection mechanism, not a substitute for insert.

**Relation to [shape-lower-bound.md](shape-lower-bound.md).** Shape observation is **one** way to escape SPUC for **tally**. Insertion is **the** documented escape for **sum**: it changes rank and aggregates along an axis without requiring monadic `shape` on rank-1 vectors. Multi-rank `+/` still **uses** shape internally (`dims`, leading extent). Transpose trials use monadic `times insert` on shape vectors to size site grids — insertion as **product fold over extents**, not addition.

## Relation to inventory and trials

- `sum` — **derived** as `+/`; reference-matched in [cases.json](../../reference/cases.json).
- `insert` — **trial-linked** via [transpose.mojj](transpose.mojj) (`iota times insert outShape`).
- `tally` / `shape` — **trial-linked** via [tally.mojj](tally.mojj) and [shape-lower-bound.md](shape-lower-bound.md); orthogonal lower bound (metadata vs fold).
- `numpy.sum` — **native-only** fold with optional `axis`; not yet tied to a primitive-basis minimality proof separate from `+/`.

No checked-in `*.mojj` re-derives monadic `+/` from a smaller leaf set (unlike `tally` from `shape`). This is not a proof that the specific `insert` leaf is indispensable in every combined basis: another capability could perform the required traversal/aggregation.

## Executable follow-ups

Run from the repository root, using the pinned Mojo toolchain:

```sh
pixi run python tests/trials/primitive-basis/dyadic-wiring.py
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/sum.mojo
```

These are standalone focused trials; the existing indexing and `*.mojj` tasks do not automatically run them. [sum.mojo](sum.mojo) directly calls `Insert[Plus].monad`, not an optimizer or parser alias. It checks rank, complete shape, dtype and atoms against literal expectations, rather than comparing one native result with another as its oracle:

- All four Int layouts above; all three Float64 layouts from [shape.mojo](shape.mojo), with atoms `[0.5,-1,2,0]`: `[4] → []: 1.5`, `[2,2] → [2]: 2.5 -1`, `[1,2,2] → [2,2]: 0.5 -1 2 0`. Only the vectors witness Corollary A; higher ranks witness B. Elementwise `y+y` and scalar extension retain each input shape with independently specified atom results.
- Rank-1-cell sum on the Int `[2,3]` matrix gives `[2]: 6 15`; prefix agreement with `[10,20]` gives `[2,3]: 11 12 13 24 25 26`, while a length-3 prefix fails agreement.
- Int and Float64 scalars and singleton vectors retain their atom and become/remain scalars. Empty vectors yield typed scalar zero; `[0,3]` yields typed `[3]` zeros; `[2,0]` and `[0,0]` yield typed `[0]` empties. Int `[0,2,3]` yields `[2,3]` zeros and `[2,0,3]` yields `[0,3]` empty. Bool `[true,false,true]` sums to Int `2`, empty Bool vector to Int `0`, `[0,2]` to two Int zeros, and `[2,0]` to Int `[0]` empty; scalar/singleton Bool and `[1,0]` remain Bool because no addition runs.
- Projected Int `[3,-1,4]` sums to `6`, while repeating its first atom yields `9`. For `[Int.MIN,Int.MAX,1]`, the native right fold raises overflow while left grouping yields `0`; `[Int.MAX,1,-1]` right-folds successfully to `Int.MAX` while left grouping raises. Float64 `[1,1e16,-1e16]` yields right-fold `1` (vector fast path and `[3,1]` generic path) versus left-grouped `0`; the four-atom layout witness above also yields balanced-tree `0` versus right-fold `1`.

The existing [test_verbs.mojo](../../test_verbs.mojo) already covers a Float64 cancellation vector, singleton and `[2,0]` cases. The new trial reuses that cancellation ravel to discriminate balanced/axis grouping, and adds the seven-layout/rank/dtype assertions and controls listed here. It does not check every dtype/layout combination, NaN payloads, optimizer paths, NumPy reductions, J execution, or parser depth. The bounded enumerator and these native witnesses are evidence for the stated model/implementation behavior, not exhaustive whole-language minimality proofs.

Verification on base revision `590af38640c831412b337ab6ca3bdf81eae43187`, Mojo `1.1.0 (8189361e)`: both commands above passed; the native trial also passed with default FP settings, and the unchanged `shape.mojo` passed with `--fp-mode contract=off`. The native sum trial also passed on `afd9e03` with contraction disabled. Broad test/demo/package builds were intentionally skipped for this trial-only change.

## Can `mean`’s fork be replaced with `numpy.mean`?

**No general substitution preserves current Mojj behavior (high confidence for this revision).** Default `numpy.mean` averages all atoms, whereas `mean` is the leading-axis fork `(+/ % #)`. Selecting `axis=0` fixes the matrix axis choice but does not fix rounding order, zero signs or the accepted input domain. This is a substitution result, not a proof that the `insert` leaf is indispensable in every basis.

[mean-substitution.mojo](mean-substitution.mojo) calls actual public `Expr["mean"]`, `Expr["+/ % #"]` and typed `Fork[Insert[Plus], Divide, Tally]`, checking each against literal expectations. It separately calls both public `numpy_mean` functions (default and `axis=0`) and their `Expr["numpy.mean"]` spellings. It reuses [sum.mojo](sum.mojo)'s rank/full-shape/dtype/atom assertions, adds exact Float64 bit comparisons for finite results, and checks NaN classification and rejection messages. All successful outputs below are Float64; `[]` denotes scalar output shape, `[0]` an empty vector.

| Input (Float64 unless stated) | Current `mean` / fork | `numpy.mean` default | `numpy.mean` axis `0` |
| --- | --- | --- | --- |
| `[1,2,3,4]`, shape `[4]` | `[]: 2.5` | `[]: 2.5` | `[]: 2.5` |
| `0…5`, shape `[2,3]` | `[3]: 1.5 2.5 3.5` | `[]: 2.5` | `[3]: 1.5 2.5 3.5` |
| Empty, shape `[0]` | `[]: NaN` | `[]: NaN` | `[]: NaN` |
| Empty, shape `[0,3]` | `[3]: NaN NaN NaN` | `[]: NaN` | `[3]: NaN NaN NaN` |
| Empty, shape `[2,0]` | `[0]: empty` | `[]: NaN` | `[0]: empty` |
| `[1,1e16,-1e16]`, shape `[3]` | `[]: 1/3` | `[]: +0.0` | `[]: +0.0` |
| Same cancellation atoms, shape `[3,1]` | `[1]: 1/3` | `[]: +0.0` | `[1]: +0.0` |
| `[-1e16,1e16,1]`, shape `[3]` | `[]: +0.0` | `[]: 1/3` | `[]: 1/3` |
| `[-0.0]`, shape `[1]` | `[]: -0.0` | `[]: +0.0` | `[]: +0.0` |
| Scalar `-0.0` | `[]: -0.0` | `[]: +0.0` | Rejects: `axis out of range` |
| Int `[1,2,3,4]` / Bool `[true,false,true]` | `[]: 2.5` / `[]: 2/3` | Rejects both: `require Float64` | Rejects both: `require Float64` |

**One sufficient witness against both candidates:** the nonempty Float64 vector `[1,1e16,-1e16]`. The fork's right fold sums to `1`, then divides by `3`, yielding bits `0x3fd5555555555555`. Both NumPy candidates sum these three contiguous atoms forward and yield `0x0000000000000000`. Rank, shape and dtype agree, so the mismatch is numerical, independently of empty or matrix behavior. The `[3,1]` case also distinguishes right-folded leading cells from the forward axis lane. Singleton negative zero independently distinguishes `0x8000000000000000` from `0x0000000000000000`. See [`Insert`](../../../src/mojj/verbs.mojo), [`numpy_reductions.mojo`](../../../src/mojj/numpy_reductions.mojo) and [`_pairwise_sum.mojo`](../../../src/mojj/_pairwise_sum.mojo) for the respective implementations.

**Empty mean and J are separate questions.** Current Mojj's fork computes IEEE `0.0 / 0` on the empty Float64 vector; both NumPy candidates also return NaN. The `empty-mean` record in [results.json](../../reference/results.json) pins **J 9.6.3's Float64 scalar zero**, using the runtime hashes in [runtime.json](../../reference/runtime.json). That historical report is from revision `f6b05c82ac3251876a2e8a8af394f52581ebfcee` and also records Mojj zero then; it is not evidence for current Mojj empty-mean behavior. Current [cases.json](../../reference/cases.json)'s `empty-mean` expectation is `different`. Thus neither current Mojj operation matches that J result. A fresh run of this corpus input on checksum-pinned J 9.6.3 (macOS arm64) also returned Float64 scalar zero. The other witnesses compare Mojj paths only.

**Bounded agreement only:** all forms agree bit-for-bit on the `[1,2,3,4]` Float64 vector; `axis=0` also agrees on the `[2,3]` matrix above and on the shapes/NaN classification of the tested empty layouts. NaN payload/sign equality is not asserted. These controls do not establish equivalence for arbitrary Float64 vectors or matrices. A replacement would require a narrower, separately justified contract or changed semantics; neither is implemented here.

Focused replay on `a06744dc86c1519ef22e3ca98c23ed00a8ee2a44`, Mojo `1.1.0 (8189361e)`, passed:

```sh
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/mean-substitution.mojo
```

For the independent J replay, the reference harness verified the pinned executable and libraries, then ran this sentence with its standard `emit` helper:

```j
'empty-mean' emit (+/ % #) (0$0.0)
```

The recorded line was `RESULT|empty-mean|8|0||0` (Float64, rank zero, no dimensions, value zero). J reported the pinned 9.6.3 version and completed the script.

The mean trial covers the native command above and the one J reference case. Default FP settings, long pairwise reductions, arbitrary axes, NaN payloads, malformed nouns and broad suites were outside this replay.
