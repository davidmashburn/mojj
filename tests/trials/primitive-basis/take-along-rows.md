# Select measurements within each observation

The [CLI trial](take-along-rows.mojj) derives **rank-two, last-axis selection
with equal row counts** using three billed leaves:

```text
takeAlongRows is gather rank 1
indices takeAlongRows source
```

Read it as “gather the supplied measurements from each observation row.”
For source shape `[h,w]` and Int64 index shape `[h,k]`, row `r` receives its
own caller-supplied index vector. Output `[r,c]` is source `[r,j]`, where
`j = indices[r,c]` for nonnegative indices and `j = w + indices[r,c]` for
negative ones. `k` need not equal `w`; selections may repeat, omit, or reorder
measurements. The phrase receives the original index noun unchanged, on the
left; the reference receives data first:
`numpy_take_along_axis(source, indices, -1)`.

`rank 1` applies dyadic `gather` to corresponding vector cells. `gather`
checks indices within each row, so invalid columns cannot silently spill into
another row. No host constructs a candidate gather map, normalizes indices,
broadcasts inputs, or chooses a verb. No reference operation occurs in the
candidate. The [typed replay](take-along-rows.mojo) evaluates the exact
`Expr["gather rank 1"]`; [the audit](take-along-rows.py) checks CLI/replay
body identity.

The five-selection fixture is deliberately discriminating: its second row's
controls `0 _2 2 _1 0` select `20 21 22 22 20`; a flat gather would produce
`10 21 12 22 10`. The rectangular three-row fixture also gives each row a
different permutation, rather than relying on one shared reversal.

## Leaf accounting and scope

Under [the project counting rules](../../../docs/PRIMITIVE-BASIS-COUNTING.md),
the distinct billed meanings are dyadic **`gather`**, the **`rank`**
conjunction, and the **Bool literal `1`** (read as a cell rank by `rank`).
Binding and application are free.
Fixtures, reference calls, and test assertions are outside the candidate.
This is a **three-leaf upper bound for the checked fragment**, with no
minimality or performance claim. It retains both gather and rank as
dependencies; it does not eliminate either.

The admitted fragment uses dense owned Bool, Int64, or Float64 data and
owned Int64 indices, both rank two with the **same leading extent**. Each
used index must lie in `[-w,w)`. Empty selections `[h,0]` work, including
zero-width data. With zero rows, `[0,w]` data and `[0,k]` indices work when
`w > 0` or `k == 0`. The missing `[0,0]` / `[0,k>0]` corner and row singleton
broadcasting prevent a whole-word equivalence claim.

CLI fixtures construct Int64 empties with `iota 0`: `reshape 0` would instead
create Bool storage and fail the reference's Int64-index admission check.

## Admissions and counterexamples

Each outcome below is checked in the typed replay. Representative cases also
run through the actual CLI, including its public `numpy.take_along_axis`
word. Error messages are checked by the CLI harness but are not part of the
equivalence claim.

| Inputs / control | Candidate | Public reference |
| --- | --- | --- |
| Data `[2,3]`, indices `[2,5]`, valid signed columns | Selects five values per row | Same |
| Indices `[2,1]` containing `3`, `_4`, `Int.MIN`, or `Int.MAX`, width 3 | Raises | Raises |
| Data `[2,3]`, indices `[3,1]` | Raises: frame agreement | Raises: broadcast mismatch |
| Data `2 3 reshape 10 11 12 20 21 22`, indices `1 2 reshape 2 0` | Raises: frame agreement | `[2,2] [12,10,22,20]` |
| Data `1 3 reshape 10 11 12`, indices `2 2 reshape 2 0 _2 _1` | Raises: frame agreement | `[2,2] [12,10,11,12]` |
| Row extents `0` and `1`, either direction, including `k=0` | Raises: frame agreement | Empty `[0,k]` |
| Data `[0,3]`, indices `1 2 reshape 99` | Raises: frame agreement | Empty `[0,2]`; unused bounds are not checked |
| Data `[0,0]`, Int64 indices `[0,2]` | Raises: gather index out of range | Empty `[0,2]`, source dtype |
| Data `[2,0]`, Int64 indices `[2,0]` | Empty `[2,0]`, source dtype | Same |
| Data `[2,0]`, indices `[2,1]` containing zero | Raises | Raises |
| Bool, exact Float64, or near-integral Float64 (`1.000000000000001`) indices | Accepts valid converted columns | Rejects non-Int64 controls |
| Empty Bool or Float64 indices `[2,0]` | Accepts | Rejects dtype even without atoms |
| Fractional `0.25`, infinite, or NaN indices | Raises | Raises (non-Int64 dtype) |
| Vector `2 0` indices on `[2,3]` data | Reuses vector across rows | Rejects unequal ranks |
| Scalar `1` index on `[2,3]` data | Returns vector `[11,21]` | Rejects unequal ranks |

The empty-frame discrepancy comes from `rank_dyad` evaluating a prototype
cell to determine the output shape/dtype. For `[0,k]` indices it fills a
synthetic row with zero indices; gathering that row from a width-zero data
prototype fails when `k > 0`. The reference instead returns immediately when
the output has zero atoms. This is an admission difference, not just an
error-message difference. Singleton frames also require exact equality in
the rank implementation; they do not implement NumPy's broadcasting.

## Reproducible checks and evidence

Tested against source revision `4abe99139329215aac3d0f7a895d6786c2a37ef8`
plus these new trial files, using pinned **Mojo 1.1.0 (8189361e)** on
macOS arm64. Run from the repository root:

```sh
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/take-along-rows.mojj
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/take-along-rows.mojo
pixi run python3 tests/trials/primitive-basis/take-along-rows.py --cli-controls
```

The typed replay passed:

- **5,130 exhaustive small inputs**: `h in 0..2`, `w in 0..3`, `k in 0..2`,
  every index matrix with entries in `[-w,w)`, and three source dtypes.
  The two known zero-row/zero-width/nonzero-selection shapes are excluded
  here and checked as counterexamples instead. This set has **54 typed-empty
  inputs**; nonempty selections from an empty source axis have no valid
  index matrix.
- **432 wider/order fixtures**: `h in {1,2,4}`, `w in {1,3,12}`,
  `k in {0,1,5,17}`, four deterministic row-dependent patterns, and three
  dtypes. These include 108 more typed-empty inputs and selecting every
  special Float64 bit pattern.
- For all **5,562 valid evaluations**, the candidate and **both signed native
  axes `1` and `-1`** match a separate nested-row/column coordinate
  expectation: **11,124 native-axis comparisons**, plus 5,562 candidate
  comparisons. Assertions cover exact dtype, rank, dimensions, length,
  storage-buffer lengths, ordered atoms, and unchanged input nouns.
  These are evaluation counts: wider patterns repeat some empty controls
  and overlap the exhaustive small set.
- Float64 comparison uses UInt64 bits, including signed zeros, infinities,
  quiet/signaling NaNs with payloads, and positive/negative subnormals.
  Int64 fixtures include both extremes and values beyond Float64's exact
  integer range. Bool fixtures distinguish row and column order.
- **90 admission controls**: 42 native-only successes (36 singleton
  broadcasts and 6 empty-prototype counterexamples), 21 candidate-only
  successes (15 dtype and 6 rank differences), and 27 paired rejections.
  The coordinate expectation independently agrees with all 90 native
  admissions, shapes, and successful results. All 21 candidate-only successes
  also match independently specified output dimensions, dtype, and values.

The **20 actual CLI admission controls / 40 calls** passed: the candidate
accepts 9 and the native word accepts 7, with every expected result and
diagnostic matched. This includes unused invalid indices when broadcasting
to zero rows, and explicit Int64 empty fixtures. The **10 three-way CLI
fixtures / 30 displayed results** also passed `DERIVED_CHECK=1`: candidate,
public reference, and independently specified expected noun match in every
block. All three commands above exited successfully.

Confidence is high for the replayed fragment; the general public operation
remains underived. A replay mismatch or changed rank/gather semantics would
invalidate that fragment claim. Source atom values are selected fixtures,
not exhaustive.
Other ranks/axes, `axis=None`, borrowed or malformed storage, overflow,
allocation limits, and modifier-substitution behavior are unverified.
No core source changed: full `pixi run test`, `demo`, `package-smoke`, and the
unrelated native indexing sweeps were skipped.
