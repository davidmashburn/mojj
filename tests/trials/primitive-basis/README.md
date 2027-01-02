# Primitive-basis trials

Runnable Mojj phrases that show how public array words decompose under a fixed leaf set. See [PRIMITIVE-BASIS.md](../../../docs/PRIMITIVE-BASIS.md). Public-word census: [inventory.md](inventory.md).

## Inventory census

Parsed from [inventory.md](inventory.md) (`python3 tests/trials/primitive-basis/audit_inventory.py`).

**222** rows — 5 derived, 2 native, 215 trial.

| Status | Count |
| --- | ---: |
| `derived` | 5 |
| `native` | 2 |
| `trial` | 215 |
| `open` | 0 |

### What remains without a linked trial

| Kind of row | Count |
| --- | ---: |
| One-argument words | 0 |
| Two-argument words | 0 |
| Words with both valences | 0 |
| Modifiers | 0 |
| Typed APIs | 1 |
| Basis-wide topics | 1 |

Of these rows, 0 are words.

The two unlinked rows cover loading OpenBLAS and comparing the upstream
NumPy and SciPy inventories. A trial may use a word as an input to another
construction or check just one way of calling it. For example, the normal
tail uses `erfc` as a leaf. To see which words the constructions actually
depend on, read the [trial dependency report](phrase-ledger/outputs/witnesses.md).
Neither count measures the minimum basis. Run `pixi run test-primitive-basis-inventory` to check
the counts, duplicate names and local file links.

To see how the five derived words are built, try
`bin/mojj explain --definition mean`, then replace `mean` with `sum`, `dot`,
`sin` or `cos`. The parser compiles the same [five phrases](../../../src/mojj/_syntax.mojo)
into templates. A definition can use earlier entries, so opening `mean`
reveals `sum divide #` and opening `sum` reveals `plus insert`. The
[syntax tests](../../test_derived_definitions.mojo) compare each word
with its parenthesized expansion, including literal types and argument
roles. Diagnostics still point to the single word in the input.

[Guarded average](numpy-average-mean.md) compares two callable replacements
for bare `numpy.average`. Run [average-guards.mojj](average-guards.mojj)
for successful calls and [numpy-average-mean.mojo](numpy-average-mean.mojo)
for bit patterns, invalid inputs and the explicit-axis boundary.

### Wiring and repetition

[wiring.mojj](wiring.mojj) shows how to swap two arguments with `reflex`
and how to write a capped fork as `of`. The [parser](../../../src/mojj/_syntax.mojo)
gives `identity` and `right` the same meaning in both valences, so they
share one row. Likewise, `cap square plus` builds the same composition
as `square of plus`. The two spellings give no independent basis reduction.

Two applications of `increment` give `increment of increment`. For a
two-argument call the left input stays fixed, so `plus repeat 2` becomes
the fork `left plus plus`. The last trial shows why rank matters. On a
matrix, `tally atop plus` counts each scalar separately, while `tally of
plus` counts the rows of the whole result. These are fixed examples.
They leave arbitrary ranks and repeat counts open.

### Drop by keeping the other end

To drop two items from the front of a five-item list, take the last
three. To drop two from the back, take the first three. The same rule
works independently on each selected axis. In [drop-take.mojj](drop-take.mojj),
`retained take right` does the slicing. Binding the count to `1` gives
`behead`, and binding it to `_1` gives `curtail`.

Two details keep the arithmetic in range. A scalar acquires an axis of
width one per count. Decrementing the shape before a zero-padded take
and incrementing afterwards makes those missing widths one. For each
nonnegative count, subtract the width. For a negative count, add it.
Keep this result only when its sign bit differs from the original count.
A count of −2 on a width of 5 moves to 3, keeping the first three.
A count of −6 moves to −1, so the unchanged sign tells us to take zero.
The calculation never negates a count, even at the Int64 minimum.

The trial uses integral scalar or vector counts and valid shapes with enough
axes, including promoted scalars. The named reference path runs the same
phrase after applying the usual cell ranks and converting controls to an
integer list. It shares conversion of infinities and diagnostics with native
`drop`. The explicit phrase alone has no such conversion step.
The [one-axis proof](../lean-rewrite-checks/DropTake.lean) checks the
signed counts against the old clipped interval. The [native tests](../../test_arrays.mojo)
compare slices with independent source coordinates on a 2-by-3-by-4 array.

### Two ways to append items

Read `append rank _1` as “append each pair of corresponding items.”
That is dyadic `stitch`. For example, stitching `1 2` to `3 4` gives
rows `1 3` and `2 4`. Dyadic `laminate` instead makes each argument
one item, then appends them. The same inputs give rows `1 2` and `3 4`.
Leaving a scalar alone lets append extend it to the other item's shape.

[assemble-items.mojj](assemble-items.mojj) also builds both monads.
For `laminate`, prepend a one to the shape. For `stitch`, make a table
whose row count is the tally and whose column count is the product of
the remaining axes. In each case reshape the ravel to the new dimensions.

To extract the first or last item, take one item from that end, then
gather index zero. The take supplies a fill item when the leading axis
is empty. A scalar index removes the axis even for a zero-width item.

The [native tests](../../test_arrays.mojo) check each dyad on 144 input
pairs and include hand-calculated results for padding and extension.
The [reference tests](../../test_dyadic_bodies.mojo) also compare the
named joins with the written phrases on 14,400 ordered pairs of shapes
and dtypes. They check the two different diagnostics for mismatched
stitch frames. The raw phrases run only on manageable cells or on
examples known to fail before allocation.
For example, rank may allocate a prototype row for an empty frame.
Native stitch can infer the shape without building that row and reports
its own error when leading counts disagree.

## Runnable Mojj checks

`pixi run test-primitive-basis-mojj` evaluates every `*.mojj` file here with `bin/mojj run` (one fresh REPL per file), then runs [boolean.py](boolean.py). The script phrases in [boolean.mojj](boolean.mojj) are part of that loop; the Python checker reproduces the exhaustive two-input gate classification from the basis doc (assertions on universal gates and `less` closure). [paired-gates.mojj](paired-gates.mojj) compares all four gates built from `less` and `1` on bits, including scalar extension and empty results. Native gather/index sweeps live under `pixi run test-primitive-basis-indexing`.

The aggregate `pixi run test` and the manual Linux shards use
`pixi run test-primitive-basis-grouped`. This task checks every display and
keeps a fresh Mojo REPL per file. It uses the CLI's sentence submission,
scope, assignment and display code, with up to 24 statements per cell to
reduce repeated compilation. The runtime parser predicts which assignments
introduce verbs for expanding later sentences. Each cell checks the order
and number of statement and verb markers against the compiled assignments.
The grouped and compiled runners reuse the [classifier](classify.mojo)
binary in `build/trial-classifier`. The cache key includes the machine
architecture, classifier source, library sources and Pixi manifest and lockfile.
A read-only checkout uses the per-user cache instead.

`pixi run test-explain` also checks [one written call for every registered
recipe](../../test_explain_trials.py). It expands aliases with the compiled
trial runner, asks the CLI which recipe matches the outer call and checks
that the same match appears in the full explanation. A call directly
to the native target cannot substitute for the written derivation.

The grouped driver accepts the same one-line trial subset as [compiled.py](compiled.py).
It stops at the first error in each file. Use `test-primitive-basis-mojj` to
exercise the ordinary line reader and command-line entry point or to isolate
a failing sentence. Neither grouping nor the classifier runs in the regular CLI.

To reproduce one manual Linux CI job, run

```sh
MOJJ_TRIAL_IDLE_SECONDS=600 pixi run --locked test-primitive-basis-grouped --shard 3/8
```

The optional idle limit bounds silence on the CLI's standard output,
including startup and shutdown. Each display restarts the timer. A timeout
stops that trial's process group, prints its partial output, fails the run
and allows the other trials to continue. Set a whole number of seconds
from 1 to 86400 or omit the setting for no limit.

Shards are numbered from one and balanced by nonblank,
noncomment line count. Run all eight at the same revision for complete coverage.
Only shard one runs `boolean.py`. Explicit trial paths and `--shard` are mutually
exclusive.

For a shorter feedback loop, `pixi run test-primitive-basis-compiled` builds
groups of these files with a fresh Mojo `Session` per file. It always checks
the derived results and witnesses below. The same path and shard options
apply, restricted to this directory. The runtime parser identifies verb
bindings for expansion, and each compiled assignment must agree. The compiled
and grouped runners support one-line expressions and `name is ...` bindings.
Declare any `modifier name operand is ...` forms at the start of the file.
Each declaration is validated once. Later sentences receive just the
declarations they use, including uses inside expanded verbs. Keep running
the CLI suite for the prompt, REPL transport and command handling.
On an M4 with Mojo 1.1.0, one run of 54 files checked 679 displays in
369 seconds with a peak process size of 9.6 GB. On smaller machines,
pass individual paths to reduce the size of each compilation.

Add `--exact` to compare each result in a `source is` block with its first
result before checking the display text. This also checks dimensions,
dtype and every atom, including Float64 bits. For example, empty Bool
and Float64 vectors both display as `[]` but fail the exact check.
Unpaired displays still use their text witnesses.

Add `--reference` to check each display and each noun assignment against
the same expression with optimization disabled. This catches a different
kind of error. A derived phrase and its native comparison can both use
the same shortcut and agree even when the shortcut changes the answer.
The reference checks include displays outside source blocks. Each
assignment reads the previous bindings before the new value is stored.
Verb definitions are checked when applied. Both switches can run together.

```sh
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/scan-reductions.mojj
```

The [signed grid fold](iota-open.md#6-signed-mixed-radix-fold) tests a
replacement for monadic `iota`. Its native sweep checks dtype, shape and
ordered values. Run its separate dependency check to compare the staged
phrases with the typed replay and count the leaves.

### Derived check (`DERIVED_CHECK=1`)

Pass trial paths to evaluate only those files; [boolean.py](boolean.py) is skipped for explicit paths. With `DERIVED_CHECK=1`, the runner compares every display sentence in each `source is …` block: all results in the block must print identically (so a transpose block may check `derived`, `|: source`, and `numpy.transpose source` together). The runner also checks the exact number of displays.

```sh
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/fliplr.mojj tests/trials/primitive-basis/flipud.mojj
```

Printed lines must match exactly (`shape [2, 3] [3, 2, 1, 6, 5, 4]`, etc.). Float64 `[0.0, 1.0, 2.0]` does not match Int64 `[0, 1, 2]` ([iota-open.md](iota-open.md)). For trials with unpaired displays, [witnesses/](witnesses/) pins every output line in order. These cover arithmetic, Boolean tables, increment, iota, rot90 and scalar derivations. Check new witnesses against the intended values, shapes and dtypes before adding them. External scripts without source blocks retain the last-two-lines comparison when there are at least two results.

## Scans and truth reductions

[scan-reductions.mojj](scan-reductions.mojj) compares ten phrases with six
native words. The [domain notes](scan-reductions.md) explain how a prefix
of a reversed reduction follows left-to-right Float64 order and why a
whole Float64 sum needs a different construction.

[truth-reductions.mojj](truth-reductions.mojj) compares Boolean negation
and sum with `numpy.any`, `numpy.all` and `numpy.count_nonzero`. The trial
also flattens the input, compares each atom with zero and reduces with
`and`. Empty insertion already returns Boolean true. Cases include
signed axes, empty lanes, signed zero, NaNs and infinities.
[Lean](../lean-rewrite-checks/TruthReductions.lean) checks the lane
identities. [Mojo](../../test_recipes.mojo) checks the actual noun
metadata, errors and optimized execution against the written phrases.

## Ordering, Float64 and numerical methods

Run `pixi run sh tests/trials/primitive-basis/predicate-status/check.sh`
from the repository root with a C compiler available. The [probe](predicate-status/check.mojo)
reads all standard floating-point exception flags before and after NaN,
zero, finiteness and sign-bit tests, plus Float64 negation, magnitude and
truth reductions.
The [rounding probe](predicate-status/rounding.mojo) compares the result bits
and flags of the names and their [floor formulas](rounding.mojj) against
direct calls to libm `ceil` and `trunc`. It also checks `halve`, `sign` and
`numpy.sign` against their native implementations, including signaling
NaNs. The [pairwise probe](predicate-status/minimum.mojo)
compares both named extrema, `numpy.multiply` and `plus` with their native
calls on Cartesian pairs of exceptional values. It checks that adding an
unused Int64 to an empty Float64 array leaves the flags alone. It also checks the
raw minimum phrase's result bits and compares its flags with and without
optimization, including when a right signaling NaN may be skipped.
The [angle probe](predicate-status/scales.mojo) compares each conversion
of 1.0 with rebuilding its factor by division. The result bits agree,
but only the divisions raise inexact from a clear starting state.
The [log sigmoid probe](predicate-status/log_expit.mojo) checks the negative
zero tail, underflow boundaries and native fallback for NaN payloads.
The probes run with default
contraction and with contraction disabled. They start with clear flags
and repeat with invalid and inexact already raised.

| Start with | See how to |
| --- | --- |
| [Counting with empty rows](empty-rows.md) | Build `0 1 … n−1` with shape, reshape, append and a right fold. [Lean](../lean-rewrite-checks/RowCounter.lean) relates the signed extension to the existing grid digits. |
| [One constant](one-constant.mojj) | Construct all nine literal nouns from the stored value of π. [Lean](../lean-rewrite-checks/PiScaling.lean) checks both rounded conversion factors. |
| [Ordinary maximum](strict-maximum.mojj) | Reverse the order on each side of strict minimum. [Lean](../lean-rewrite-checks/StrictMaximum.lean) checks integer bounds, signed zeros and unordered pairs. |
| [Whole-array minimum](signed-minimum.mojj) | Take the strict minimum of the values and copy the smallest unit sign onto it. The [status probe](predicate-status/minimum_fold.mojo) checks signed zeros, adjacent values and native NaN handling. |
| [Pairwise minimum](pair-min.mojj) | Broadcast both inputs with `copysign`, restore their signs and reduce each ordered pair. The [bit proof](../lean-rewrite-checks/PairMinimum.lean) excludes exception flags when a reduction stops at a NaN. |
| [Ordering](order-reductions.md) | Sort by gathering in stable index order and break ties at the first occurrence, including NaNs. |
| [Typed selection](selection.mojj) | Pick signed units or angles with two-entry tables, make the input dtype’s zero and reflect log sigmoid. |
| [Float64 fields](float-fields.md) | Recover the sign of negative zero, identify infinities and NaNs, and construct sign and angle. |
| [Centered data](centered.md) | Derive population variance from the mean and squared deviations while preserving the summation order. |
| [NaN-aware reductions](nan-reductions.md) | Decide when to replace missing values in place and when to remove them. |
| [Sampled data](sampled.md) | Build total and cumulative integrals from the same panels and form a gradient from neighboring samples. |
| [Log sigmoid and softplus](log-sigmoid.md) | Add one in log space or share a small correction between two functions. |

Run the [compiled checks](compiled.py) with both `--exact` and
`--reference` for these files. Each note links to the executable trial
and states its input domain.

## From indices to algorithms

* [Copy by counts](copy-gather.md) finds the source row for every output
  position by counting how many runs have ended.
* [Flat take](flat-take.md) picks individual atoms by gathering from a
  raveled array. The shape of the indices determines the result shape.
* [All-axis flip](flip-rank3.mojj) saves the shape and reverses the flat
  list. Compare with [reversing one axis](flip-single-axis.md), where the
  other coordinates must stay in place.
* [Suffixes](suffix.md) keep a window. [Outfixes](outfix.md) keep its
  complement. [Axes](axes.md) determine which cells a verb sees.
* [Contraction](contraction.md) pairs cells and folds the products.
  [Insertion](insertion.md) counts the rows smaller than a key.
* [Row flooding](flood-row.md) chooses between the nearest marked cells
  on either side. [Differentiation](derivative.md) composes product and
  chain rules alongside the original calculation.

## Scientific constructions by domain

The linked notes give input restrictions and counterexamples. In particular,
a grid check leaves the values between grid points open.

| Question | Trials |
| --- | --- |
| Which operations share a kernel or a selector? | [Aliases](aliases.md), [circle words](circle-words.md), [angle units](angles.md) |
| How do we handle the last bit? | [Rounding](rounding.md), [spacing](spacing.md), [nonfinite inputs](finitize.md) |
| When can a simpler expression preserve rounding? | [Elementary functions](elementary.md), [small exponentials](expm1.md), [logarithm grids](log-grid.md) |
| How do we preserve a sign or a small tail? | [Quadrants](quadrants.md), [hypotenuse](hypotenuse.md), [error function](error-function.md), [normal tail](normal-tail.md) |
| When can we share intermediate values? | [Normalization](normalized.md), [log products](log-products.md), [log odds](logit.md), [entropy](entropy.md) |
| How do we handle special points and weights? | [Removable singularities](removable.md), [Bessel functions](bessel.md), [Simpson integration](simpson.md) |

## Typed checks

Run `pixi run test-primitive-basis-typed` for examples that need Mojo
types, explicit buffers or a particular order of floating-point operations.
The task disables multiply-add contraction. Each link describes the domain
where the comparison applies.

* [Packing bits](packing.md), [joining and selecting](join-select.md),
  [sampled lists](sampled-list.mojo) and [interpolation](interpolation.md)
* [Pairwise distances](spatial.md), [sparse rows](csr.md),
  [two equations](solve-two.md) and [seeded matrix products](matmul-seeded.md)
* [Clenshaw recurrence for scaled Bessel functions](clenshaw.md)

## Scientific recipes and maximum

[scientific-recipes.mojj](scientific-recipes.mojj) checks finite and
infinite values on real and Boolean nouns. The [compiler](../../../src/mojj/_recipes.mojo)
recognizes two ways to test for each signed infinity. Compare with
`equal bind _` or `equal bind __`, or combine `numpy.isinf` with a sign test.
Combining the two signed tests with `or` recovers `numpy.isinf`.
The trial also writes out the whole finite test and counts finite
values along the last axis.
[Float fields](float-fields.mojj) and [reflected comparisons](comparison-reflect.mojj)
cover `unequal reflex` and `equal bind 0`. The sigmoid
shortcut requires Float64 input. Other dtypes retain the original
composition and its validation behavior. These
monadic recipes make no claim about dyadic meanings or fork ranks.

[skip-minimum.mojj](skip-minimum.mojj) builds whole-array `numpy.nanmin`
from `numpy.min`. The all-NaN test distinguishes a lane of NaNs from
one containing a real positive infinity. The [status probe](predicate-status/minimum.mojo)
compares the named operations with native reductions, including signaling NaNs.

[maximum-minimum.mojj](maximum-minimum.mojj) negates both Float64 arguments,
applies `numpy.minimum`, and negates the result to obtain `numpy.maximum`.
For a single array, negate it before and after reducing with `numpy.min`
to get `numpy.max`. Use `numpy.nanmin` for `numpy.nanmax`. An axis goes
on the inner reduction. The checks include signed zero, infinities,
NaNs, empty arrays and trailing-axis broadcast. [Native tests](../../test_extrema_bodies.mojo)
compare payload bits and errors that the CLI displays cannot distinguish.

[shared-scalars.mojj](shared-scalars.mojj) checks where several words agree.
For a reciprocal, put one on the left of division. For integer or
Boolean negation, subtract from zero. On Float64 the trial flips the
sign on a copy of one, then transfers it back to the original magnitude.
This also exchanges the two zeros. The [arithmetic tests](../../test_arithmetic_bodies.mojo)
check the corresponding bits for signaling NaNs.

On Float64 and Int64 inputs, positive, real and conjugate return their
argument. Only real also accepts Bool. On Float64 and ordinary Int64
inputs, negative acts like negate. At the Int64 minimum, NumPy wraps
and Mojj negate rejects overflow. Multiplying by negative one with
`numpy.multiply` covers the full Int64 range. For Int64 and Bool,
`less bind 0` reads the sign bit. Each public word keeps its dtype rules.
For standard deviation, take the square root of variance over the same
axis. This fifth recipe passes the axis through to `numpy.std`.
The [statistics replay](../../numpy/statistics/checks.mojo) checks
exact bits for the fixture corpus with both settings of `keepdims`.

## Monadic increment

[increment.mojj](increment.mojj) shows `greater_equal` (monad) agrees with `plus bind 1` on an Int64 scalar, a Float64 scalar, and vectors. Overflow is not in the script because it would stop the run: the native increment reports `Int overflow in increment`, while `plus bind 1` reports `Int overflow in addition`. A phrase using `1 plus` as a right-section does not parse; `bind` supplies the left argument.

## Shape observation and tally (SPUC lower bound)

[shape-lower-bound.md](shape-lower-bound.md) argues what monadic `tally` requires outside shape-preserving unary composition. Native check: `mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/shape.mojo`. Phrase derivation of leading count from `shape`: [tally.mojj](tally.mojj).

## Rank-2 transpose (thirteen leaves)

The phrase in [transpose.mojj](transpose.mojj) builds a gather index map without `|:` or a precomputed table. It matches `numpy.transpose` on a 2-by-3 sample and on empty shapes 2-by-0 and 0-by-2 ([transpose.mojo](transpose.mojo) sweeps smaller extents).

### Which leaves look derivable today?

| Leaf / constant | Role here | Verdict |
| --- | --- | --- |
| `tally`, `ravel`, `reshape`, `0` | Size the site grid via `iota tally (ravel (outShape reshape 0))` | **Drop from this phrase**: `iota times insert outShape` (or `iota head outShape times tail outShape`) matches on 2-by-3. `insert` is billed as its own leaf ([counting rules](../../../docs/PRIMITIVE-BASIS-COUNTING.md#modifiers)). |
| `stitch`, `head`, `tail` (swap line) | `swappedShape is (tail stitch head) of shape` | **Partial**: for rank two only, `reverse of shape` swaps the two axes and removes `stitch` from the swap; `head` / `tail` stay for `outWidth` and the index (`tail shape source`). |
| `tally` (monad) | Not used after the site-grid change | Elsewhere derivable as `head of (append bind 1) of shape` ([tally.mojj](tally.mojj)). |
| `shape`, `iota`, `floor`, `divide`, `residue`, `times`, `plus` | Watershed-style coordinates and row-major flat index | **Keep** for this construction; no shorter Mojj phrase tested without them. |
| `gather`, `ravel`, `reshape` | Reindex idiom from the moving-atoms section | **Keep** unless the basis admits a single take primitive instead. |

### Shorter runnable phrase (tested)

```text
swappedShape is reverse of shape
sites is iota times insert outShape
```

Full body is in [transpose.mojj](transpose.mojj). Leaf count for *this* derivation is **thirteen**: drop `stitch`, `head`, monadic `tally`, and literal `0`; add `reverse` and `insert`.

### What we did not shorten

- **Without reverse**, `(tail append head) of shape` suffices for two axes because each length is a scalar. For general item joins see [Two ways to append items](#two-ways-to-append-items).
- **Gather path**: `outShape reshape … gather ravel source` is the same structural move as `indices gather (ravel source)` in [reindex.mojo](reindex.mojo).
- **Public `|:`**: remains the readable word; this trial only bounds implemented primitives.

## Rank-2 column reverse / `numpy.fliplr` (fourteen leaves)

Output shape matches the source. Row-major flat index is `outRow * width + (width - 1 - outCol)` using the same watershed site grid as transpose. [fliplr.mojj](fliplr.mojj) matches `numpy.fliplr` on a 2-by-3 sample and on empty shapes 2-by-0 and 0-by-2.

Compared to the thirteen-leaf transpose phrase, drop axis-swap `reverse` and add dyadic `minus` plus literal `1` for the mirrored column coordinate. No shorter Mojj phrase was tested.

```text
sourceFlat is (outRow times outWidth) plus ((outWidth minus 1) minus outCol)
```

## Rank-2 row reverse / `numpy.flipud` (fifteen leaves)

Output shape matches the source. The same watershed site grid supplies `outRow` and `outCol`. Row-major flat index is `((head outShape) - 1 - outRow) * outWidth + outCol`. [flipud.mojj](flipud.mojj) matches `numpy.flipud` on a 2-by-3 sample and on empty shapes 2-by-0 and 0-by-2. Compared to the fourteen-leaf `fliplr` phrase, add monadic `head` as `outHeight`.

```text
rowPart is (outHeight minus 1) minus outRow
sourceFlat is (rowPart times outWidth) plus outCol
```

A one-line `sourceFlat` with `times` and `plus` misparses (same class of issue as rank-3 transpose); the `rowPart` assignment is required.

## Transpose at arbitrary dense rank

[Callable packed transpose](transpose-packed-callable.md) removes singleton
axes and packs empty arrays as a zero-length vector before using the retained
NumPy permutation. The resulting 16-leaf monad handles dense ranks above 64
and huge empty shapes. The [phrase ledger](phrase-ledger/README.md) records
the rank, parser and storage limits of substitution.

Both [storage guards](transpose-validate.md) cost one extra leaf. The
copying guard handles valid empty and high-rank inputs that the empty
selection rejects. Session lookup can hide malformed storage from both.
The dyadic trials compare
[axis ordering](transpose-axis-order.md) and an [offset fold](transpose-offset-fold.md)
with native control validation and rank behavior.
[Stable positions](search-positions.md) derive both insertion bounds from
argsort. With consecutive boundaries the transpose cell uses 21 leaves,
plus two for rank.

A separate [segmented copy](copy-segmented.md) trial bounds the position
vectors used by dyadic copy and documents the remaining allocation limits.
The [split mean trial](mean-dyad-bounded.md#splitting-count-conversion-and-skipping-uniform-indices)
avoids the uniform index vector and bounds each half of count conversion.

### Rank-3 full axis reversal (`numpy.transpose` / monadic `|:`)

[transpose-rank3.mojj](transpose-rank3.mojj) extends the rank-2 watershed split to three axes: peel the trailing output width, then split the remaining sites into middle and leading coordinates. Row-major indices use `outCol * srcLead + outRow * srcMid + zCoord` with `srcLead is times insert behead shape source` and `srcMid is tail shape source`. The 2-by-2-by-2 sample matches `numpy.transpose` and `|:`.

**Phrase limits (not primitive gaps).** Parentheses are not valid in Mojj sentences, so a single line like `outCol times srcLead plus outRow times srcMid plus zCoord` does not parse as three summed products. Chained `plus` must be split across assignments (`colPart plus outRow`, then `partAB plus zCoord`). Rank-two [transpose.mojj](transpose.mojj) uses the same split via `colPart` and `sourceFlat`. Avoid binding names such as `outPlane`; the parser treats `out` as a modifier prefix.

Native checks: [transpose.mojo](transpose.mojo) and [flipud.mojo](flipud.mojo) sweep rank-two extents 0 through 2; [transpose-rank3.mojo](transpose-rank3.mojo) sweeps all three axes (`pixi run test-primitive-basis-indexing`).

## Rank-2 flip-all / `numpy.flip` (composition)

On rank-2, mirroring every axis matches `numpy.flipud numpy.fliplr` in application order. [flip-rank2-compose.mojj](flip-rank2-compose.mojj) witnesses that against monadic `numpy.flip` on 2-by-3 and empty shapes. A single gather map (both axes mirrored) is in [flip-rank2-all.mojj](flip-rank2-all.mojj).

## Rank-2 `numpy_swapaxes` (0↔1) as transpose

For a matrix, swapping axes 0 and 1 is the same permutation as moving axis 0 to the end or reversing the axis order. The typed export `numpy_moveaxis` is not callable in phrases; [moveaxis-rank2.mojj](moveaxis-rank2.mojj) implements `moveAxis is (axisOrder of left) transpose right` with `axisOrder is (rotate bind 0 1) of (tail minus head)` for moves `0↔1`. [swapaxes-rank2.mojj](swapaxes-rank2.mojj) also witnesses gather and `bind transpose` routes on rectangular, singleton, and empty matrices. [swapaxes-rank2-compose.mojj](swapaxes-rank2-compose.mojj) compares monadic `|:` and `numpy.transpose`.

## Swapping the first two axes of a rank-three array

[swapaxes-rank3.mojj](swapaxes-rank3.mojj) groups each trailing row as one
cell. For input shape `h w d`, the cells form a matrix of shape `(h*w) d`.
A `w` by `h` table selects cell `column + row * w` at each output position.
Gather carries all `d` elements of that cell together, giving shape `w h d`.
The reference is the existing dyadic transpose with axis order `1 0 2`.

## Reverse leading items at any rank

[reverse-leading.mojj](reverse-leading.mojj) splits the construction into three verbs.

```mojj
signedShape is (negate of tally) append (behead of shape)
backwardSites is ravel of iota of signedShape
backwardItems is shape reshape (backwardSites gather ravel)
```

For a two-by-three matrix, `signedShape` returns `_2 3`. Its index grid
lists `3 4 5` before `0 1 2`. This reverses the rows while preserving
their contents. A scalar has tally one, so its only index is zero.
Restoring the original shape makes the result scalar again. For an empty
array, the index grid is empty even when the first dimension is huge.

## Rank-2 monadic `reverse` / `|.` (gather)

J-style monadic `reverse` on a matrix reverses the leading axis only (same values as `numpy.flipud`, not `numpy.flip`). [reverse-2d.mojj](reverse-2d.mojj) uses the flipud watershed index; chained `minus` needs parentheses like [flipud.mojj](flipud.mojj). Witnesses `reverse` and `|.` on 2-by-3 and empty shapes.
