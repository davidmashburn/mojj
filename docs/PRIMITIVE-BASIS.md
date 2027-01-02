# Which operations does Mojj need?

A minimum is meaningful once we fix what a definition may use. If a single primitive can interpret an encoded Mojj program, a count of one hides the whole language inside it. For each candidate below, count the supplied operations, give an executable derivation, and identify what breaks when an operation is removed. Readability then decides which derived words a programmer should see. [Counting rules](PRIMITIVE-BASIS-COUNTING.md) fix how literals, wiring, modifiers such as `insert`, and host code are billed, and what it means for a derivation to match a word, including dtype and error diagnostics.

## How small can an encoded computational basis be?

What makes S and K enough for general computation? S can pass one
argument to two functions, and K can discard an argument. Together they
can eliminate every binding in a closed untyped lambda term. The
[Lean translation](../tests/trials/lean-rewrite-checks/README.md#from-lambda-terms-to-s-and-k)
preserves successful call-by-name evaluations. For every Church numeral
`n`, the translated zero test selects the right truth value and the
translated successor produces a readable numeral for `n + 1`.
This assumes unbounded expressions and reduction.
It leaves Turing completeness of the public Mojj language open.

Two combinators suffice for an executable slice. The [constructive trial](../tests/trials/primitive-basis/constructive/README.md) builds NAND, shape, tally, ravel, axis-reversing transpose and checked Int64 increment from S, K and application. It generates transpose indices from dimensions and checks overflow from atom bits. The same two rules implement item reshape for small, nonnegative Int64 shape vectors, including cycling and trailing empty axes. A full adder built from bit selectors gives checked Int64 scalar addition and a right-to-left vector sum. Each step checks overflow before the next addition, so even a total that would fit can fail. Subtraction uses the same adder with the second operand complemented and the carry set to one. Negation subtracts from zero. Decrement subtracts one. Signed comparison uses the sign of the difference only when the input signs agree. Otherwise the negative input is smaller. Selecting one of the two arguments then gives minimum or maximum.

The [Lean arithmetic model](../tests/trials/lean-rewrite-checks/CheckedAddition.lean) proves the adder, signed range checks and ordering rules.
[Linked proofs](../tests/trials/lean-rewrite-checks/README.md#what-the-compiled-words-compute)
connect the compiled S/K expressions to these rules and to the requirement
that every nonempty suffix sum fit in Int64.

The same bit operations also give wrapping Int64 sums, products, running
totals and adjacent differences. To multiply by a run of ones, subtract
the weight at the start of the run and add the weight just beyond its
end. For example, multiplying by `011100` in binary takes one subtraction
and one addition because 28 is 32 minus 4. The [product proof](../tests/trials/lean-rewrite-checks/RunProduct.lean)
covers every bit width. The [lane proofs](../tests/trials/lean-rewrite-checks/TruthReductions.lean)
relate running sums to folds and establish the Boolean reductions.

The same S and K evaluator handles Float64 atoms as lists of 64 bits.
For example, absolute value clears the sign bit and negation flips it.
The [binary64 proofs](../tests/trials/lean-rewrite-checks/FloatPredicates.lean)
check seven classifiers and four transformations against bit operations
for every encoding, including NaN payloads. These proofs cover the
mathematical models. Executable comparisons with Mojo check the evaluator
and the encoding on samples.

The same signed integer comparison orders two binary64 representations
with the same sign. Reverse the comparison for two negative numbers.
For opposite signs choose the negative one first, which puts negative
zero before positive zero. The [S and K definitions](../tests/trials/primitive-basis/constructive/arrays.sk)
use that order for minimum and maximum after handling NaNs. Copying
a sign only replaces the last bit of the low-bit-first list. All three
operations preserve the shape of equal-shaped Float64 inputs. A shared
[broadcast rule](../tests/trials/primitive-basis/constructive/README.md)
also handles different ranks and singleton axes for these words,
heaviside and nextafter. It constructs the two lists of input positions
before pairing the selected atoms.
The [binary64 proof](../tests/trials/lean-rewrite-checks/FloatOrder.lean)
checks the three atom models for every pair of encodings.

The price is a different representation and unrestricted expression expansion in the mathematical model. The [fixed inline bound](#how-much-can-fixed-inline-substitution-remove) applies only when replacements must fit every existing parser context.

## Boolean truth functions

On inputs already known to be bits, **integer less-than and the constant one suffice to derive every Boolean truth function**. No additional Boolean gate is required if the language already has that comparison, admits bits as 0 and 1, and can select, reuse and compose inputs.

Start with a useful property of two bits. The only pair for which `left < right` is true is `(0, 1)`. Comparing a bit with one therefore flips it. Flipping the left bit before comparing makes the comparison true exactly on the original pair `(1, 1)`. That gives AND. Negating AND gives NAND.

```text
belowOne is less bind 1
bothFromOrder is (belowOne of left) less right
nandFromOrder is belowOne of bothFromOrder
```

Read `0 0 1 1 nandFromOrder 0 1 0 1` across the four possible pairs. Its result is `[True, True, True, False]`. The Boolean scalar kernels use the same integer order as integer comparisons. Complement on bits is negation, AND uses the comparison above, NAND negates AND, OR applies NAND to the negated arguments, and NOR negates OR. These names keep the intermediate ideas visible. [Implementation](../src/mojj/predicates.mojo) · [Runnable Mojj definitions](../tests/trials/primitive-basis/boolean.mojj)

### Where the lower bound changes

Suppose we can select, reuse and compose inputs for free. With no gate,
we can only return a wire. Even if we also supply constants, no single
wire or constant can negate its input.

One gate suffices. Tie the two inputs of NAND together to negate a bit.
For any nonempty list of input bits, build the answer by asking one
question at a time. What should the circuit return if the first bit is
true? What if it is false? Build each smaller circuit the same way and
use the first bit to choose between them.

```text
choose p yes no = (p NAND yes) NAND ((p NAND p) NAND no)
```

When there are no questions left, the answer is a constant. Take any
original wire `x`. The expression `x NAND (x NAND x)` always gives true,
and negating it gives false. That last step explains the positive arity
requirement. With zero wires and no supplied constants there is no way
to start an expression.

The [Lean construction](../tests/trials/lean-rewrite-checks/GateBasis.lean)
implements this recipe for every finite truth table with at least one input.
The [decoder proof](../tests/trials/lean-rewrite-checks/ObservedGate.lean)
connects it to the compiled S/K definition of NAND. It proves the selected
bit can be read and that all successful reads agree. Finite Boolean
completeness alone says nothing about unbounded computation.

| Starting operations | Minimum number of added binary gates | Complete single gates |
| --- | ---: | --- |
| Two projections | 1 | NAND and NOR |
| Two projections and both Boolean constants | 1 | Six, including strict less-than |
| Two projections, integer less-than on bits, and one | 0 | AND and NOT are constructed above |

The [exhaustive checker](../tests/trials/primitive-basis/boolean.py)
starts with the available two-input truth tables and adds compositions
until the set stops growing. Run `python3 tests/trials/primitive-basis/boolean.py`
to list the winning gates. Independently, the
[Lean classification](../tests/trials/lean-rewrite-checks/GateClassification.lean)
proves that each losing gate stays inside a set of tables that excludes NAND.
For each winner it gives an explicit NAND expression.
[Replacing every NAND](../tests/trials/lean-rewrite-checks/GateUniversality.lean)
in the construction above then works at every positive arity.

The [primitive-basis trials readme](../tests/trials/primitive-basis/README.md) records how Boolean and array derivations are run together.
`pixi run test-primitive-basis-mojj` evaluates every checked-in `*.mojj` phrase, then runs [boolean.py](../tests/trials/primitive-basis/boolean.py) against the gate classification above.
[boolean.mojj](../tests/trials/primitive-basis/boolean.mojj) is part of that loop and holds the runnable order-based NAND line shown earlier.
The readme’s transpose and gather sections document the same leaf-billing choices used when a derivation is compared to native NumPy witnesses.
Native index sweeps for those array trials live under `pixi run test-primitive-basis-indexing`.

The pair **{less-than, one} is inclusion-minimal** when only wiring is free and all values are bits. Remove the constant and every remaining expression returns zero on all-zero inputs. Both projections return zero, and comparing two zeros returns false. Such an expression cannot implement NOT. Remove less-than and the only results available are an input or the constant one, which also cannot implement NOT. Neither member can be dropped from this pair, even though a different basis, {NAND}, has fewer members. Mojj already supplies integer order and one for other words. Whether either can be derived from the rest of Mojj is a separate question.

**Inclusion-minimal** and **minimum cardinality** answer different questions, and whole-language counts must say which rule applies. In the wiring-only bit fragment, {less-than, one} needs two listed members but adds zero binary gates; {NAND} lists one member yet requires counting that gate as primitive when comparisons and constants are not free. Across Mojj, integer order and one are already billed for arithmetic and comparison, so Boolean completeness may add no new gate while the visible basis still names both operations. A census of the full language should state whether shared primitives are charged once across valences, whether public Boolean dyads (for example `and`, `or`, dyadic `square`) count as leaves or as expansions, and whether a single mega-primitive would hide the rest of the vocabulary—the same constraint stated in the introduction.

### What a public word adds

Mojj accepts numeric 0 and 1 at its Boolean dyads, including a documented tolerance near floating-point one. Both inputs must satisfy that domain. For example, `0 and 2` raises an error even though the left bit alone determines the truth result. The order formula above assumes validation has already happened. Numeric complement of the integer 2 returns −1, and empty insertion has an identity for AND and OR while NAND and NOR raise an error. Shape agreement, result dtype, empty inputs and these additional meanings belong to the public verb. [Boundary and truth-table tests](../tests/test_predicates.mojo)

## What the first pass establishes for arrays

A lower bound can identify a *capability* before it identifies a particular primitive.

**Shape-preserving unary closure (SPUC).** Seed monads map each atom independently and restore `source.dims()` (Mojj’s `_monad_shape` / `_UnaryWord` pattern). Close them under monadic composition (`of` / `Atop` on cells). Nouns are **ravel-equivalent** when they share dtype and row-major atom sequence.

> **SPUC ravel invariant.** Let `A` and `B` be ravel-equivalent nouns on which a SPUC monadic expression `E` is defined. Then `E(A)` and `E(B)` are ravel-equivalent (induction on the SPUC grammar; proof in [shape-lower-bound.md](../tests/trials/primitive-basis/shape-lower-bound.md)).

**Corollary (tally lower bound).** Rank is invisible in the atom stream: ravel-equivalent layouts such as `1 2 3 4 5 6` and `2 3 reshape` of those atoms agree on every SPUC map yet monadic `tally` returns `6` and `2`. SPUC also preserves rank on positive-rank inputs, so it cannot return the scalar tally of a three-item vector. Monadic `tally` is therefore outside SPUC. The full basis needs some route beyond it; **monadic `shape` is one sufficient repair** (derive tally as `head of (append bind 1) of shape`), not the only conceivable escape — reductions, gather, and dense unpack also carry dimension information. [Argument and witnesses](../tests/trials/primitive-basis/shape-lower-bound.md) · [Native SPUC check](../tests/trials/primitive-basis/shape.mojo) · [Inventory rows for `shape` and `tally`](../tests/trials/primitive-basis/inventory.md)

Given shape observation, monadic tally itself is derivable. Take the shape, append a one, and read the first entry.

```text
leadingCount is head of (append bind 1) of shape
```

An atom has no axes, so the appended one becomes its count. For every positive rank, the first axis supplies the count. A 2-by-0 matrix thus has two leading items and a 0-by-2 matrix has zero, even though both contain zero atoms. The runnable phrase returned `1 3 0 2 2 0` for an atom, a three-item list, an empty list, and matrices of shapes 2-by-3, 2-by-0 and 0-by-2 respectively. The glyph `#` also supports replication with two arguments, spelled `copy` or `filter`. [Runnable tally derivation](../tests/trials/primitive-basis/tally.mojj) · [Public tally](../src/mojj/verbs.mojo)

Multiplying an input by itself describes `square`. A derivation of the whole glyph `*:` must also account for two-input `nand`, along with dtype and overflow behavior. The whole-language basis remains open. [Square implementation](../src/mojj/verbs.mojo)

### Moving existing atoms

Fix a single dense source and supply an Int64 tensor whose shape is the desired output shape. Each entry is a valid flat source index. In this model the exact minimum number of data-moving verbs is **one**. The existing word `source numpy.take indices` copies the source atom at each index into that output position. Zero verbs leave only literals and input projections. Given an arbitrary Float64 vector and a control selecting its second atom twice, none of those projections or fixed literals can produce the requested vector for every source.

The same function has a structural definition, `indices gather (ravel source)`. The trial compares the two ways to move atoms for all shapes through rank two with extents zero through two, all valid nonnegative index maps between them, and each supported dtype. The count is 1,551. The argument for sufficiency applies at every supported rank. Constructing the index tensor, generating new values, combining different sources, and choosing what to do with an invalid index are separate problems. [Native reindexing trial](../tests/trials/primitive-basis/reindex.mojo)

The [point-free phrase](../tests/trials/primitive-basis/flat-take.md)
`right gather (ravel of left)` gives that definition a name. The
[block proof](../tests/trials/lean-rewrite-checks/Gather.lean) also
covers negative Int64 indices, repeated positions and rejection outside
the source. When the right argument has Int64 atoms, the compiler can
substitute `numpy.take`. If its native checks fail, the original gather
decides the result or error. Boolean and Float64 controls always follow
the written phrase.

In the other direction, the named `numpy.take` uses this phrase as its
reference definition. It checks the source, Int64 indices and NumPy
shape limits before gathering. If the gather fails, the native call
supplies the bounds diagnostic. The typed API's selected axes and
wrap and clip modes stay outside this flat definition.

Reversing **every** axis takes a shorter route. Read
[`shape reshape (reverse of ravel)`](../tests/trials/primitive-basis/flip-rank3.mojj)
as “save the shape, reverse the flat list, restore the shape.” In a
2-by-3 array the last atom of row two becomes the first atom of row
one. In any shape with `n` atoms, output position `i` reads position
`n - 1 - i`. The [index proof](../tests/trials/lean-rewrite-checks/FlipAll.lean)
shows why this works across all axes. The compiler can use `numpy.flip`
for this monad. If NumPy rejects the layout, the written phrase decides
the outcome. A selected axis still needs a different rule.

The reference body for monadic `transpose` [folds the axis widths into a grid of addresses](BASIS-AT-A-GLANCE.md#how-do-we-transpose-any-number-of-axes). It handles any rank with one phrase. The [signed iota fold](BASIS-AT-A-GLANCE.md#how-do-we-count-without-a-counting-primitive) builds the digits for each axis. Both definitions use the same `table` modifier, so the expanded reference table counts 32 leaves. The fixed-rank trials below count the dependencies of each individual construction.

For rank-two transpose, the output shape swaps the leading and trailing axes. Each output site gets coordinates with the same `floor` and `residue` split used in the [worklist watershed](../examples/algorithms/worklist-watershed.mojj) (`rows is floor sites divide width` and `columns is width residue sites`). A valid flat source index is `outCol * srcWidth + outRow` under row-major layout. The runnable phrase matches `|:` and `numpy.transpose` on a 2-by-3 sample and on typed empty shapes `2 0` and `0 2` without supplying a pre-built index map. Under the [counting rules](PRIMITIVE-BASIS-COUNTING.md#modifiers), which bill `insert` as its own leaf, the checked-in phrase counts **thirteen** primitives: `shape`, `reverse`, `tail`, `iota`, `times`, `insert`, `floor`, `divide`, `residue`, `plus`, `ravel`, `reshape`, and `gather`. A longer variant in the trial readme sized the site grid with `tally`, `ravel`, `reshape`, and `0`, and swapped axes with `(tail stitch head) of shape`, for fifteen counted leaves. [Runnable transpose derivation](../tests/trials/primitive-basis/transpose.mojj) · [Native transpose index trial](../tests/trials/primitive-basis/transpose.mojo) · [Leaf accounting notes](../tests/trials/primitive-basis/README.md)

The same transpose indices can drive either way to move atoms. For the 2-by-3 sample they are `0 3 1 4 2 5`. A runnable witness reshapes them to the output shape `3 2` and applies them with `indices gather ravel source` and with `source numpy.take indices`. Both print `1 4 2 5 3 6` in shape `3 2`, the same as `numpy.transpose source`. The words read the source differently. `numpy.take` flattens its data, so an index names an atom. `gather` selects leading items, which are the rows of a matrix, so `ravel` is what lets an index name an atom. Without it, `indices gather source` raises an out-of-range error, because the source has two rows and the map contains indices up to 5. The thirteen leaves above bill the structural definition. If `numpy.take` is billed as the single data-moving leaf, it replaces `gather` and `ravel`, and the same index construction counts **twelve** on this sample. [Runnable take-versus-gather witness](../tests/trials/primitive-basis/take-vs-gather.mojj) · [Gather tests](../tests/test_arrays.mojo)

For rank-two `numpy.fliplr`, the output shape matches the source and the flat index is `outRow * width + (width - 1 - outCol)` on that same site grid. The checked-in phrase drops axis-swap `reverse` and adds `minus` plus literal `1`, for **fourteen** counted leaves. It matches `numpy.fliplr` on the same 2-by-3 sample and empty shapes `2 0` and `0 2`. [Runnable fliplr derivation](../tests/trials/primitive-basis/fliplr.mojj)

First-axis `numpy.flipud` reuses that gather skeleton with `((head shape source) - 1 - outRow) * width + outCol`, adding monadic `head` for **fifteen** counted leaves. The checked-in phrase matches `numpy.flipud` on the same samples and empty shapes. [Runnable flipud derivation](../tests/trials/primitive-basis/flipud.mojj) · [Native flipud index trial](../tests/trials/primitive-basis/flipud.mojo)

Rank-three transpose adds one more `floor`/`residue` split (`midWidth is head behead outShape`) and a three-term row-major index. Mojj phrases must assign each `plus` separately because parentheses are unsupported and a single chained sentence misparses sums of products. The 2-by-2-by-2 trial matches `numpy.transpose` and monadic `|:`; [transpose-rank3.mojo](../tests/trials/primitive-basis/transpose-rank3.mojo) exhausts extents 0 through 2 on every axis.

### Representing dense nouns

A valid dense noun can be unpacked into its dtype, dimensions, and row-major atom bits. Packing those fields reconstructs it. The same trial checks that conversion for all three dtypes and includes signed zero and a NaN payload. The dimensions distinguish a 2-by-0 array from a 0-by-2 array. The dtype distinguishes empty integer and floating-point arrays with identical dimensions. The atom bits distinguish arrays with the same dimensions and dtype but different values. These witnesses establish the information a lossless representation must carry. They leave the number of operations used to access that information open.

### Arithmetic with repeated arguments

Read `square` as `times reflex` and `double` as `plus reflex`. Each
uses its argument on both sides of the dyad. The [native definitions](../src/mojj/verbs.mojo)
supply `Times` or `Plus` to the same traversal. It applies the dyad's
checked integer or Float64 operation to each atom and restores the input
shape. For example, doubling a Bool produces an Int. The Float64 loop can
process four atoms at once.

The names still matter. Integer overflow reports `square` or `double`,
where the expanded phrases report `multiplication` or `addition`.
With two arguments the glyphs `*:` and `+:` mean `nand` and `nor`.
Sharing the arithmetic leaves these public verbs, their ranks and their
derivative rules intact. The fixed-substitution count below still includes
the distinct behaviors.

Monadic `increment` matches `plus bind 1` on successful scalar and vector inputs, but its integer overflow diagnostic names `increment`, whereas the phrase reports `addition`. [Increment example](../tests/trials/primitive-basis/increment.mojj) Halving coerces to Float64 and multiplies by 0.5. Dyadic minimum and maximum also have dtype and comparison rules: in the Float64 case a strict comparison selects the left value, otherwise the right value wins, including ties and unordered comparisons. The familiar min/max formula using the sum and absolute difference can overflow even for two equal maximum integers. [Arithmetic examples](../tests/trials/primitive-basis/arithmetic.mojj) · [Native extrema](../src/mojj/real_verbs.mojo)

For **elementwise NumPy Float64** operations, reversing the order gives a smaller definition. Mojj now computes `numpy.maximum(x, y)` as `-numpy.minimum(-x, -y)` at each atom. Reversing the signs exchanges the two zero preferences. Minimum quiets the first NaN, and the outer negation restores its original sign and preserves its payload. The [Lean bit model](../tests/trials/lean-rewrite-checks/Extrema.lean) proves the identity for every pair of binary64 encodings. A [native replay](../tests/numpy/maximum/replay.mojo) checks the public verb, the written phrase and its compiled replacement against independently ordered bit patterns. This derivation leaves integer arithmetic and Mojj’s plain extrema alone.

We can build `numpy.minimum` itself from a reduction. First line up the
inputs using NumPy's trailing-axis broadcasting. A second `copysign`
restores the original sign of each left value. Swap the inputs for the
right values, then [reduce each two-item list](../tests/trials/primitive-basis/pair-min.mojj).

<pre data-mojj="mojj"><code><em>broadcastLeft</em> <em>is</em> <strong>numpy.copysign</strong> <strong>numpy.copysign</strong> <strong>left</strong>
<em>pairMin</em> <em>is</em> (<strong>numpy.min</strong> <ins>of</ins> <strong>append</strong>) <ins>rank</ins> <em>0</em>
<em>minimumByPairs</em> <em>is</em> <em>broadcastLeft</em> <em>pairMin</em> (<em>broadcastLeft</em> <ins>reflex</ins>)</code></pre>

The [proof](../tests/trials/lean-rewrite-checks/PairMinimum.lean) covers
the result bits once the operands are aligned. A pair reduction can stop
at a quiet NaN on the left before inspecting a signaling NaN on the right.
On the tested machine, native minimum raises invalid for that pair. The
named reference uses native minimum whenever the right argument contains
a signaling NaN. In the other direction, the compiler recognizes
`minimumByPairs` and calls native minimum only when the right argument
has no signaling NaN. An explicit axis inside `pairMin` also keeps the
written operations. The [runtime probe](../tests/trials/primitive-basis/predicate-status/minimum.mojo)
checks result bits and exception flags separately.

We can take [the minimum of an entire array](../tests/trials/primitive-basis/signed-minimum.mojj)
using only the two-argument `min`, `numpy.copysign`, `insert`, `ravel` and `1.0`.

<pre data-mojj="mojj"><code><em>least</em> <em>is</em> <strong>min</strong> <ins>insert</ins>
<em>signs</em> <em>is</em> <em>1.0</em> <ins>bind</ins> <strong>numpy.copysign</strong>
<em>leastSigned</em> <em>is</em> (<em>least</em> <strong>numpy.copysign</strong> (<em>least</em> <ins>of</ins> <em>signs</em>)) <ins>of</ins> <strong>ravel</strong></code></pre>

Ordinary `min` compares strictly, so adjacent floats stay distinct. On
equal zeros the right one wins. The sign fold supplies the missing rule.
Its result is negative if any input has a negative sign. For a nonzero
minimum this leaves its sign unchanged. For a zero minimum it picks
negative zero whenever present. The [Lean proof](../tests/trials/lean-rewrite-checks/SignedMinimum.lean)
compares the two right folds with a left scan seeded at positive infinity
and covers singletons separately. The named definition uses native code
for empty inputs, NaNs and explicit or inherited axes. The
[status probe](../tests/trials/primitive-basis/predicate-status/minimum_fold.mojo)
compares bits and exception flags, including the first-NaN policy.

## Checked implementations of point-free phrases

A value is finite when it is neither infinite nor NaN. Write that test once
and use it inside a larger expression.

<pre data-mojj="mojj"><code><em>finite</em> <em>is</em> <strong>numpy.isinf</strong> <strong>nor</strong> <strong>numpy.isnan</strong>
<em>allFinite</em> <em>is</em> <strong>numpy.all</strong> <ins>of</ins> <em>finite</em>
<em>allFinite</em> <em>1.0</em> <em>2.0</em> <em>3.0</em></code></pre>

### Named reference bodies

In a Mojo expression, `Expr["numpy.isfinite", optimize=False]` runs
the same fork as `finite`. The name supplies its own argument rules
and rank. For example, `numpy.any atop numpy.isfinite` gives a mask
with the input shape, since the named test has atom rank. With the
whole fork as its right operand, `atop` instead gives `numpy.any`
the entire mask and returns one Bool. Keeping the definition separate
also lets the name fit at the parser's depth limit.

The [body table](../src/mojj/_recipes.mojo) gives fifty-five monads and
fourteen dyads a reference phrase. Twelve monads describe array structure.
Two words, `stitch` and `laminate`, have definitions for both argument counts.

| Word | Reference phrase |
| --- | --- |
| <code data-mojj><strong>behead</strong></code> | `1 bind drop` |
| <code data-mojj><strong>curtail</strong></code> | `_1 bind drop` |
| <code data-mojj><strong>head</strong></code> | `(0 bind gather) of (1 bind take)` |
| <code data-mojj><strong>tail</strong></code> | `(0 bind gather) of (_1 bind take)` |
| <code data-mojj><strong>tally</strong></code> | `head of (append bind 1) of shape` |
| <code data-mojj><strong>laminate</strong></code> | `((1 bind append) of shape) reshape ravel` |
| <code data-mojj><strong>stitch</strong></code> | `(tally append ((times insert) of behead of shape)) reshape ravel` |
| <code data-mojj><strong>reverse</strong></code> | [`shape reshape (backwardSites gather ravel)`](../tests/trials/primitive-basis/README.md#reverse-leading-items-at-any-rank) |
| <code data-mojj><strong>numpy.transpose</strong></code> | `transpose` |
| <code data-mojj><strong>numpy.flip</strong></code> without an axis | `shape reshape (reverse of ravel)` |
| <code data-mojj><strong>numpy.flipud</strong></code> | `reverse` |
| <code data-mojj><strong>numpy.fliplr</strong></code> | `reverse rank _1` |

To flip every axis, reverse the atoms in row-major order and restore
the shape. [Lean checks the index identity](../tests/trials/lean-rewrite-checks/FlipAll.lean)
for arbitrary shapes and atoms. An explicit axis keeps the native operation
in both modes. For example, `numpy.flip axis 0` reverses the rows of a
matrix and preserves the order within each row.

`tally` reads the first dimension. Appending a one gives
scalars a tally of one and leaves every existing first dimension intact.
For `head` and `tail`, take one item from the chosen end. Even an empty
leading axis supplies one filled item. Gathering index zero removes the
single leading axis and keeps the item's shape.
Lean checks the [first six definitions](../tests/trials/lean-rewrite-checks/StructuralBodies.lean)
and [leading reversal](../tests/trials/lean-rewrite-checks/ReverseLeading.lean)
for valid shapes and payloads. The [Mojo tests](../tests/test_structural_bodies.mojo)
also cover storage details. Itemizing a scalar preserves its old scalar slot,
and malformed storage follows the native word's behavior. Dyadic calls
such as `take` and `copy` keep their own implementations.

For dyadic `drop`, the name still supplies rank and converts each count
to Int64. The [reference phrase](../tests/trials/primitive-basis/drop-take.mojj)
shifts the count one axis width toward the opposite end. If its sign
changes, take that signed remainder. Otherwise take zero. For example,
dropping 2 from a width of 5 gives a take of −3. Dropping −7 from the
same width gives −2 before the sign check, so nothing remains. This
works even for the smallest Int64, whose positive magnitude would
overflow. [Lean checks the arithmetic](../tests/trials/lean-rewrite-checks/DropTake.lean).
Try `bin/mojj explain --body 'counts drop items'` to see the steps.

To make a [table](../tests/trials/primitive-basis/assemble-items.mojj),
`stitch` gives each item a row. Multiply the dimensions after the first
to get the row width. A vector has no trailing dimensions, so the empty
product gives one column. A scalar produces a one-by-one table.

The [table proof](../tests/trials/lean-rewrite-checks/StitchTable.lean)
checks atom order and shows why empty arrays need a separate width check.
With shape `1 0 4611686018427387904 2`, the row is empty. A right fold
would multiply the last two dimensions first and overflow Int64.
The name uses the native shape check on empty arrays, which finds the
zero before multiplying. The bare phrase keeps its overflow error.

The [NumPy examples](../tests/trials/primitive-basis/scientific-structural-bodies.mojj)
show how rank chooses the axis to reverse. On a matrix, `reverse`
swaps the order of rows. With `rank _1` it reverses each row separately.
On a cube the same phrase reverses the rows of each plane.
The [rank proof](../tests/trials/lean-rewrite-checks/RankFlip.lean)
checks this coordinate rule at every rank of two or more.
The names keep NumPy's shape limits and require the selected axis to
exist. After checking those conditions, both flips copy an empty array
directly. Even with zero atoms, a shape can describe billions of empty
rows. Transpose still reverses the dimensions of an empty array.

Four names share the simplest [reference phrase](../tests/trials/primitive-basis/shared-scalars.mojj).
With one argument, `plus`, `numpy.real`, `numpy.positive` and
`numpy.conjugate` all return the input unchanged using `right`.
The first two accept Boolean values. The last two require Int64 or
Float64. A bare `right` has no such restriction, so the compiler keeps
it as a projection. With two arguments, `plus` still adds.

Seven more definitions reuse ordinary arithmetic. `reflex` gives the
same argument to both sides of a dyad. Binding a number on the right
holds the second argument fixed. Binding on the left fixes the first.

| Word | Reference phrase | With two arguments the glyph means |
| --- | --- | --- |
| <code data-mojj><strong>square</strong></code> | `times reflex` | `nand` |
| <code data-mojj><strong>double</strong></code> | `plus reflex` | `nor` |
| <code data-mojj><strong>increment</strong></code> | `plus bind 1` | `greater_equal` |
| <code data-mojj><strong>decrement</strong></code> | `minus bind 1` | `less_equal` |
| <code data-mojj><strong>halve</strong></code> | `divide bind (1 plus 1)` | `match` |
| <code data-mojj><strong>divide</strong></code> | `1 bind divide` | division |
| <code data-mojj><strong>negate</strong></code> | `0 bind minus` for Bool and Int64, `changeSign` below for Float64 | subtraction |

The denominator of `halve` is a closed expression. Its two ones are
the same bit used by `increment`, and adding them yields the integer two.
The native implementation multiplies by 0.5 after converting to Float64.
The [floating-point probe](../tests/trials/primitive-basis/predicate-status/rounding.mojo)
compares both result bits and exception flags.

Why does negating a float take more work? Subtracting positive zero
from zero can give positive zero. We need negative zero. And arithmetic
on a signaling NaN can change its bits.

<pre data-mojj="mojj"><code><em>signedUnit</em> <em>is</em> <em>1.0</em> <ins>bind</ins> <strong>numpy.copysign</strong>
<em>oppositeUnit</em> <em>is</em> (<em>0</em> <ins>bind</ins> <strong>minus</strong>) <ins>of</ins> <em>signedUnit</em>
<em>changeSign</em> <em>is</em> <strong>right</strong> <strong>numpy.copysign</strong> <em>oppositeUnit</em></code></pre>

Copy the input's sign onto one. Subtract that unit from zero, then
copy the opposite sign back onto the input. Only one and minus one
ever reach subtraction. [The Lean model](../tests/trials/lean-rewrite-checks/NegateCopysign.lean)
assumes those two subtractions are exact and proves the sign flip
for every Float64 bit pattern.

The named call keeps its own overflow error. For example, squaring
an integer that is too large reports overflow in `square`. Writing
`times reflex` reports overflow in multiplication.
[Arithmetic tests](../tests/test_arithmetic_bodies.mojo) check both
diagnostics, Bool promotion and Float64 bits.

The [sign trials](../tests/trials/primitive-basis/sign-bodies.mojj) distinguish
sign from multiplication. With one argument, `*` means `sign`. With two it
multiplies. The word `times` always multiplies, supplying one on the left
when given just one argument.

<pre data-mojj="mojj"><code><em>nonzero</em> <em>is</em> <strong>unequal</strong> <ins>bind</ins> <em>0</em>
<em>negative</em> <em>is</em> <strong>less</strong> <ins>bind</ins> <em>0</em>
<em>signed</em> <em>is</em> <em>nonzero</em> <strong>minus</strong> (<strong>double</strong> <ins>of</ins> <em>negative</em>)
<em>floatSign</em> <em>is</em> (<strong>plus</strong> <ins>bind</ins> <em>0.0</em>) <ins>of</ins> <em>signed</em>
<em>multiplied</em> <em>is</em> <em>1</em> <ins>bind</ins> <strong>times</strong></code></pre>

For a negative number, subtracting two turns one into minus one.
Both zeros give zero. A NaN is unequal to zero and never less than zero,
so it gives one. The comparisons and arithmetic give an integer even for
Bool input. Adding `0.0` converts the result to Float64 for floating input.
Both sign words use their native implementation for signaling NaNs so
the floating-point exception flags agree.
[Lean checks the value and type rules](../tests/trials/lean-rewrite-checks/SignLaw.lean).

The [NumPy arithmetic phrases](../tests/trials/primitive-basis/shared-scalars.mojj)
use the same idea with different input rules. `numpy.square` is
`numpy.multiply reflex`. Both wrap Int64 results, so the largest Int64
squares to one. The name rejects Bool and has atom rank. The bare
phrase also accepts Bool and has whole-noun rank. This matters inside
`tally atop numpy.square`, which counts each squared atom separately.
`numpy.reciprocal` is the one-argument form of `divide`, restricted to
Float64. This definition also runs inside the reference for
`scipy.special.expit`.

Five NumPy names use [different phrases for different input types](../tests/trials/primitive-basis/shared-scalars.mojj).
The name checks its input first, then selects one phrase for the whole array.

| Word | Float64 | Int64 | Bool |
| --- | --- | --- | --- |
| <code data-mojj><strong>numpy.negative</strong></code> | `negate` | `numpy.multiply bind _1` | rejected |
| <code data-mojj><strong>numpy.signbit</strong></code> | `(less bind 0.0) of (1.0 bind numpy.copysign)` | `less bind 0` | `less bind 0` |
| <code data-mojj><strong>numpy.absolute</strong></code> | `numpy.copysign bind 1.0` | `wrappedMagnitude` | `right` |
| <code data-mojj><strong>numpy.ceil</strong></code> | `negate of numpy.floor of negate` | `right` | `right` |
| <code data-mojj><strong>numpy.trunc</strong></code> | `(numpy.floor of numpy.absolute) numpy.copysign right` | `right` | `right` |

Why two ways to negate? The smallest Int64 has no positive counterpart.
Ordinary `negate` reports overflow there, while NumPy multiplication
wraps back to the same integer. On floats, negation flips only the sign.
Multiplying a signaling NaN by negative one could quiet it.

To read a float's sign, copy it onto one. The result is either negative
one or positive one, even for zeros and NaNs. Comparing that number with
zero finds the sign without comparing a NaN. [Lean checks both definitions](../tests/trials/lean-rewrite-checks/TypedNegation.lean)
for every bit pattern in the model.

For an integer, multiply by its own sign. [Multiplication wraps](../tests/trials/lean-rewrite-checks/ReuseSign.lean)
so the smallest Int64 stays unchanged. A Boolean is already its own
magnitude. Returning it directly preserves its type.

<pre data-mojj="mojj"><code><em>wrappedMagnitude</em> <em>is</em> <strong>right</strong> <strong>numpy.multiply</strong> <strong>sign</strong></code></pre>

For floats, copy the positive sign of one to get the magnitude.
[Rounding toward zero](../tests/trials/primitive-basis/rounding.mojj)
then means rounding that magnitude down and restoring the original sign.
Ceiling rounds down on the opposite side of zero.
[The rounding proof](../tests/trials/lean-rewrite-checks/RoundingIdentities.lean)
spells out the behavior required of floor, including the NaN payload rule.

Three [SciPy names](../tests/trials/primitive-basis/aliases.mojj) have
direct NumPy definitions. `scipy.special.cbrt`, `scipy.special.log1p`
and `scipy.special.i0` use `numpy.cbrt`, `numpy.log1p` and `numpy.i0`
respectively. Each pair already shares one Float64 kernel.

[`scipy.integrate.trapezoid`](../tests/trials/primitive-basis/sampled.mojj)
uses `numpy.trapezoid` along the same axis, defaulting to the last.
The NumPy name remains a leaf. The panel-sum recipe below covers only
vectors with no explicit axis.

Four more [runnable definitions](../tests/trials/primitive-basis/selection.mojj)
cover sign, angle, imaginary part and softplus. On integers, `numpy.sign`
is ordinary `sign`. On floats, keep the original atom for zeros and NaNs.

<pre data-mojj="mojj"><code><em>keepOriginal</em> <em>is</em> <strong>numpy.isnan</strong> <strong>or</strong> <strong>numpy.logical_not</strong>
<em>selectSign</em> <em>is</em> (<em>keepOriginal</em> <strong>gather</strong> (<strong>sign</strong> <strong>append</strong> <strong>right</strong>)) <ins>rank</ins> <em>0</em></code></pre>

This [selection](../tests/trials/lean-rewrite-checks/ReuseSign.lean)
preserves negative zero and NaN payloads. For [angle](../tests/trials/lean-rewrite-checks/Selection.lean),
use a table of positive zero and π, and keep only NaNs unchanged.
The proof models individual atoms. The [Mojo checks](../tests/test_named_bodies.mojo)
cover array traversal, accepted types and errors.

For a real array, the imaginary part is zero with the input dtype.
Taking zero atoms and reading the head yields that type's fill value.
Reshape it to the input shape. For softplus, negate the input and
the result of `scipy.special.log_expit` to keep the stable tail behavior.
The [log sigmoid](../tests/trials/primitive-basis/log-sigmoid.md) itself
subtracts `log1p(exp(-abs(x)))` from the smaller of the input and negative
zero. The reference path uses native log sigmoid if any atom is NaN,
since subtracting two NaNs can change which sign or payload survives.

The number of arguments determines the definition. In
`numpy.isinf nor numpy.isnan`, for example, `nor` combines two masks.
Its glyph `+:` would mean `double` with one argument.

| Two-argument word | Reference phrase |
| --- | --- |
| `plus` | `reflect of ((reflect of left) minus right)` on integers and bits, `left minus (negate of right)` on finite floats |
| `numpy.add` | `plus` on numeric pairs, `or` on two masks |
| `numpy.subtract` | `minus` on numeric pairs |
| `numpy.multiply` | `times` on numeric pairs, `and` on two masks |
| `numpy.divide` | `divide` on Float64 pairs |
| `and` | `((less bind 1) of left) less right` |
| `nand` | `(less bind 1) of and` |
| `or` | `nand bind (less bind 1)` |
| `nor` | `(less bind 1) of or` |
| `greater` | `less reflex` |
| `equal` | `(less nor greater) and bothOrdered` |
| `unequal` | `(less bind 1) of equal` |
| `less_equal` | `less or equal` |
| `greater_equal` | `less_equal reflex` |
| `numpy.minimum` | `broadcastLeft pairMin (broadcastLeft reflex)` |
| `numpy.maximum` | `numpy.negative of ((numpy.negative of left) numpy.minimum (numpy.negative of right))` |
| `stitch` | `append rank _1` |
| `laminate` | `append bind ((((reshape bind 1) of (0 bind less) of tally of shape) append shape) reshape ravel)` |

For `plus`, `reflect` is `_1 bind minus`. Pair atoms by leading
agreement and promote before negation. Nonfinite pairs use native addition.
The [four NumPy arithmetic words](../tests/trials/primitive-basis/broadcast-arithmetic.mojj)
line up axes from the right instead. A mask paired with an integer
supplies zero or one. Subtracting two masks is an error. Even one bit
can cause overflow. Adding true to the largest Int64 or subtracting
true from the smallest makes the name retry the whole operation with
[wrapping arithmetic](../tests/trials/lean-rewrite-checks/README.md#multiplying-broadcast-pairs).

Try [the two joins](../tests/trials/primitive-basis/assemble-items.mojj)
on `1 2` and `3 4`. Stitch appends corresponding items, giving rows
`1 3` and `2 4`. Laminate appends whole arguments as items, giving
`1 2` and `3 4`. Read its body as `append bind asItem`. To make an
item, test whether the rank is positive. Reshape the scalar `1` to that
length. This prepends `[1]` to an array's shape, even when the array
is empty. A scalar gets `[]`, so append can extend it across the other item.

The named stitch uses native code for empty inputs. Rank can build an
enormous prototype row even when the result has no rows. The name
also keeps its leading-count diagnostic and checks that padded rows
fit before using rank. The [frame proof](../tests/trials/lean-rewrite-checks/DyadicStitch.lean)
covers shape and atom order for agreeing frames.

[Equality](../tests/trials/primitive-basis/comparison-reflect.mojj)
needs two questions. Does either argument come before the other? Can
both be ordered at all?

<pre data-mojj="mojj"><code><em>ordered</em> <em>is</em> (<strong>less</strong> <ins>bind</ins> <em>_</em>) <strong>or</strong> (<em>0</em> <ins>bind</ins> <strong>less</strong>)
<em>bothOrdered</em> <em>is</em> <strong>and</strong> <ins>bind</ins> <em>ordered</em>
<em>sameByOrder</em> <em>is</em> (<strong>less</strong> <strong>nor</strong> <strong>greater</strong>) <strong>and</strong> <em>bothOrdered</em></code></pre>

Only positive infinity needs the second test. All other numbers,
including negative infinity, are below positive infinity. A NaN passes
neither test. The bit `0` keeps integer comparisons exact. Using
`0.0` instead could raise the inexact flag while converting a large
integer to Float64.
Without `bothOrdered`, two NaNs would compare equal because neither is
less than the other. The [proof](../tests/trials/lean-rewrite-checks/EqualityFromLess.lean)
uses the same tolerance as the underlying comparison in each direction.
It never assumes that approximate equality is transitive.

Read `less or equal` as two tests on the same inputs. If either input
is NaN, neither test succeeds. With two arguments, `reflex` swaps
the operands. If the shapes disagree, the named comparison reports the
lengths in their original order.

Equality also defines several masks. `numpy.isnan` is `unequal reflex`
because only NaNs differ from themselves. `numpy.logical_not` is
`equal bind 0` because the relative tolerance cannot turn a nonzero
number into zero. The [scalar proof](../tests/trials/lean-rewrite-checks/ComparisonBodies.lean)
allows any nonnegative lower bound for that tolerance test.
[Native checks](../tests/trials/primitive-basis/predicate-status/check.mojo)
also cover signaling NaNs and the smallest subnormal. These comparisons
check the bits before doing arithmetic that could raise a floating-point flag.

Compare directly with each infinity. A value is infinite if either
comparison holds, and finite if it is neither infinite nor NaN.

<pre data-mojj="mojj"><code><em>positiveInfinity</em> <em>is</em> <strong>equal</strong> <ins>bind</ins> <em>_</em>
<em>negativeInfinity</em> <em>is</em> <strong>equal</strong> <ins>bind</ins> (<strong>negate</strong> <em>_</em>)
<em>infinite</em> <em>is</em> <em>positiveInfinity</em> <strong>or</strong> <em>negativeInfinity</em>
<em>finite</em> <em>is</em> <em>infinite</em> <strong>nor</strong> <strong>numpy.isnan</strong></code></pre>

Infinities bypass the tolerance test, so the largest finite number
still compares unequal to `_`. [Lean checks all four results](../tests/trials/lean-rewrite-checks/InfinityLaw.lean)
against the Float64 fields. Negating the constant once lets both
comparisons share the same infinity literal. The compiler also recognizes
`equal bind __` and the phrases that combine `numpy.isinf` with the sign bit. Keeping these as
separate recipes avoids a circular definition.

The four gates start with a pair of bits. On bits, `less bind 1`
flips its input. AND asks whether the flipped left bit is less than
the right bit. Only a pair of ones can make that true. To get OR,
flip both inputs before NAND. [Try the truth tables](../tests/trials/primitive-basis/paired-gates.mojj).

The named gate checks shape agreement, then converts each participating
pair to bits, left first. Two numbers can each count as one even if they
compare unequal to each other. An empty result can skip an invalid scalar.
[Lean checks the gates](../tests/trials/lean-rewrite-checks/PairedGates.lean)
for any finite sequence of pairs given the same conversion and agreement.
The [dyad checks](../tests/test_dyadic_bodies.mojo) also exercise NumPy
broadcasting, both signs of zero and NaN payloads.
[Lean proves the maximum identity](../tests/trials/lean-rewrite-checks/Extrema.lean)
for every pair of binary64 encodings in the bit model.

`head`, `tail` and `reverse` share their phrases with compiler recipes.
The same holds for `numpy.maximum`, `numpy.isfinite`, `numpy.any`,
`numpy.max`, `numpy.nanmax`, `numpy.ptp`,
`numpy.std`, `numpy.deg2rad`, `numpy.rad2deg`, `scipy.special.expit` and
`scipy.special.softplus`. The named word checks its input domain first.
For instance, the angle conversions require Float64 even though
multiplication accepts integers. An axis reaches every reduction
in the body. In `numpy.ptp axis _1`, both extrema use the last axis.

A body can depend only on earlier definitions. For example, `numpy.any`
negates the result of `numpy.all` on the negated input. For a whole array,
`numpy.all` is `(and insert) of (unequal bind 0) of ravel`. The
comparison returns bits even for a singleton. Empty `and` insertion returns
true. The [lane proof](../tests/trials/lean-rewrite-checks/TruthReductions.lean)
assumes the conversion to bits and a flattened list in storage order.

For a whole array, `numpy.count_nonzero` is
`(plus bind 0) of sum of (unequal bind 0) of ravel`. Empty insertion
returns integer zero. A singleton retains its Boolean type until the
final addition of zero. Every intermediate count fits in Int64 because
it is at most the number of input atoms.

With an explicit or inherited axis, `numpy.all` and `numpy.count_nonzero`
use native reductions.
For example, `numpy.any axis 0` needs one answer per column of a matrix.
Flattening the matrix would give just one answer for the entire input.
For the two written insertions above, the compiler can call the native
whole-array kernel directly. If the kernel rejects the original shape,
the compiler keeps the written phrase. For example, flattening a rank-65
array before comparing atoms avoids the kernel's 64-axis limit.

The compiler can still recognize the reverse construction. A fast path
may have a narrower domain than the name it calls. In particular, summing
a truth mask with `numpy.sum` can exceed an intermediate size limit on empty shapes that
`numpy.count_nonzero` accepts. That recipe cannot define the name.

By default, [`numpy.diff`](../tests/trials/primitive-basis/scan-reductions.md)
works along the last axis. In each row, `behead` supplies the later
items and `curtail` the earlier ones. Numeric rows use
`(behead minus curtail) rank 1`. Boolean rows use
`(behead unequal curtail) rank 1` to keep the result Boolean.
If checked subtraction overflows, the name uses native wrapping
subtraction. The [Lean model](../tests/trials/lean-rewrite-checks/Difference.lean)
checks the operand order, row boundaries and whole-array retry.
Empty arrays also use the kernel so a shape like
`[0, Int.MAX]` needs no prototype row. A selected axis always uses
the kernel, even when it names the last axis.

Run [`bin/mojj explain --body tally`](CLI.md#read-a-named-words-reference-body)
to see this chain for one name.
The [dependency inventory](../tests/trials/primitive-basis/phrase-ledger/outputs/reference-bodies.md)
shows each written phrase, its direct dependencies and the leaves that
remain after expanding other named bodies.
[Contract checks](../tests/test_named_bodies.mojo) compare reference
results, shapes, atom bits and errors against the typed implementations.
Optimized expressions and direct typed calls retain native implementations.
The public vocabulary and the count of words that can be replaced inline
are unchanged.

### Compiling a phrase

The compiler can run the finite test as one classifier and feed it straight
to the reduction. For example, `numpy.sum of finite` counts finite atoms
without storing a Bool for each one. The sum of any supported classifier
can use the same kernel as `numpy.count_nonzero`. A strided axis may
still use a temporary mask, and the written sum handles empty Bool
arrays with an explicit axis to retain its size checks.

You can write out either side of the test. Each of these phrases
selects the same implementation on valid inputs.

<pre data-mojj="mojj"><code><strong>numpy.isinf</strong> <strong>nor</strong> <strong>numpy.isnan</strong>
(<strong>numpy.isposinf</strong> <strong>or</strong> (<strong>equal</strong> <ins>bind</ins> <em>__</em>)) <strong>nor</strong> <strong>numpy.isnan</strong>
((<strong>equal</strong> <ins>bind</ins> <em>_</em>) <strong>or</strong> (<strong>equal</strong> <ins>bind</ins> (<strong>negate</strong> <em>_</em>))) <strong>nor</strong> (<strong>unequal</strong> <ins>reflex</ins>)</code></pre>

The matcher follows the two gates in the definition. At each arm it
accepts the exact name or its comparison-based definition. Reversing the
arms or adding a rank changes the tree and stops the whole match.
[The Lean model](../tests/trials/lean-rewrite-checks/MaskRecognition.lean)
checks the bit-level meaning of successful matches. The evaluator still
checks the input and can fall back to the written phrase.

[Inspect the plan](CLI.md#count-finite-values-without-a-mask) without supplying data.

```sh
bin/mojj explain --folds 'numpy.sum of (numpy.isinf nor numpy.isnan)'
```

The baseline matters. On 65,536 Float64 atoms the written fork and sum
took 46.65× as long as the direct count. Starting from
`numpy.sum of numpy.isfinite` reduced that ratio to 1.44×. The
[measurements](../tests/perf/phrase-optimizer/README.md#checked-reductions)
are medians of ten paired timings in one process. At that length the
range recipe measured 1.95× and standard deviation showed no clear gain.

The [recipe table](../src/mojj/_recipes.mojo) pairs written phrases with
implementations. At compile time the parser records each recipe's outer
operation and leading word. Lookup can rule out a candidate by those
keys and the number of arguments before building a tree for comparison.
For example, grouping consecutive calls can only produce a composition.
The three difference recipes start with `behead` but require an outer
`rank`, so `behead behead samples` skips all three.

Both item selections start with `0 bind gather`. The sign
of the count bound to `take` determines which end to read. A
match still requires the operator tree, argument roles, leaf names and
the types and values of bound literals to agree. Spacing and redundant
parentheses do not matter. The lookup form of integer magnitude checks both entries
of the table `1 _1`, in order. Changing either sign, using a Float64
entry, or appending even an unused third value keeps the written form.

While grouping calls and compositions, one lowering pass keeps each
candidate's parsed tree and ordered stages after its first lookup. The
cache key is the recipe's index, so two candidates starting with the
same word stay distinct. Every use still checks the current source. The
cache ends with that pass.

The compiler also checks consecutive calls. For example,
`numpy.sqrt numpy.var axis _1 samples` uses the same entry as
`(numpy.sqrt of numpy.var axis _1) samples`. Only the innermost call
can take two arguments. In `(plus insert) (plus bind 0) (rows (less insert) keys)`,
the comparison receives both `rows` and `keys`. Each outer call receives one
result. The compiler only joins calls that match a recipe or another
supported optimization. The original parse
tree still supplies the description. No input values or answers are cached.

An implementation can also sit inside a larger `of` chain. In
`double of numpy.sqrt of numpy.var of square`, read from right to left.
Square each input, compute the standard deviation of those squares,
then double the result. Only the two middle stages form the recipe.
`bin/mojj explain --recipes` shows this match.

At each join the compiler reads up to four stages from either side.
Two neighboring stages can sit many parentheses away from the join.
The search follows each path up to the parser's depth limit of 16.
Deeper subtrees built during optimization can still hide a match.

Consider a modifier that doubles a verb by composing it with itself.
Once both four-stage windows are full, doubling again repeats the
same boundary unless the depth limit hides a stage. The compiler can
[reuse a failed lookup](../tests/trials/lean-rewrite-checks/RepeatMiss.lean).
A match can require new nodes along both paths, so regrouping skips a join
if it would grow the node list past four times its original size. A
skipped join keeps the written computation.

Regrouping preserves stage order, stops at other combinators such as
`atop`, and passes a second argument only to the innermost stage.
The [composition model](../tests/trials/lean-rewrite-checks/Composition.lean)
checks that regrouping preserves results and early errors given the same
stage behavior. The [span proof](../tests/trials/lean-rewrite-checks/RecipeSpan.lean)
shows why the bounded windows suffice for these checks. A match crosses
the join, so it consumes at most three of the four slots on either side.
A fourth slot reveals any remaining context. Each native substitution
still needs its own evidence.

The [native sweep](../tests/trials/lean-rewrite-checks/check_spans.mojo)
checks all 429 parenthesizations of each of six eight-stage chains.
It follows the final tree to check stage order, the exact matched
occurrence and which arguments reach it. For example, the search
recipe takes two arguments. It can run at the inner end of a chain
but receives only one argument in the middle. The sweep also compares
cached and uncached grouping on shared trees with 65,536 stages.
Run it with
`pixi run mojo run -I src tests/trials/lean-rewrite-checks/check_spans.mojo`.

| Written phrase | Native word | One-argument domain |
| --- | --- | --- |
| `unequal reflex` | `numpy.isnan` | Bool, Int64, Float64 |
| `equal bind 0` | `numpy.logical_not` | Bool, Int64, Float64 |
| `(less bind 0.0) of (1.0 bind numpy.copysign)` | `numpy.signbit` | Float64 |
| `equal bind _` | `numpy.isposinf` | Bool, Int64, Float64 |
| `equal bind (negate _)` or `equal bind __` | `numpy.isneginf` | Bool, Int64, Float64 |
| `numpy.isposinf or numpy.isneginf` | `numpy.isinf` | Bool, Int64, Float64 |
| `numpy.isinf nor numpy.isnan` | `numpy.isfinite` | Bool, Int64, Float64 |
| `numpy.isinf and numpy.signbit` | `numpy.isneginf` | Bool, Int64, Float64 |
| `numpy.isinf and (numpy.logical_not of numpy.signbit)` | `numpy.isposinf` | Bool, Int64, Float64 |
| `numpy.reciprocal of increment of numpy.exp of numpy.negative` | `scipy.special.expit` | Float64 |
| `(numpy.minimum bind (negate 0.0)) minus (numpy.log1p of numpy.exp of numpy.negative of numpy.absolute)` | `scipy.special.log_expit` | Float64 without NaNs |
| `numpy.negative of scipy.special.log_expit of numpy.negative` | `scipy.special.softplus` | Float64 |
| `numpy.copysign bind 1.0` | `numpy.absolute` | Float64 only |
| `right numpy.multiply ((gather bind 1 _1) of (less bind 0))` | `numpy.absolute` | Int64 only. Bool would widen and Float64 would fail. |
| `right numpy.multiply sign` | `numpy.absolute` | Int64 only. Bool would widen and Float64 multiplication can retain negative zero. |
| `numpy.multiply reflex` | `numpy.square` | Int64 or Float64. Bool keeps logical AND. |
| `times bind 0.017453292519943295` | `numpy.deg2rad` | Float64 |
| `times bind 57.29577951308232` | `numpy.rad2deg` | Float64 |
| `(least numpy.copysign (least of signs)) of ravel` | `numpy.min` | Nonempty Float64 without NaNs, whole array only |
| `numpy.negative of numpy.min of numpy.negative` | `numpy.max` | Float64, optional axis |
| `numpy.negative of numpy.nanmin of numpy.negative` | `numpy.nanmax` | Float64, optional axis |
| `numpy.max minus numpy.min` | `numpy.ptp` | Float64, same optional axis on both arms |
| `numpy.sqrt of numpy.var` | `numpy.std` | Float64, same optional axis |
| `numpy.logical_not of numpy.all of numpy.logical_not` | `numpy.any` | Bool, Int64, Float64, same optional axis |
| `(and insert) of (unequal bind 0) of ravel` | `numpy.all` | Bool, Int64, Float64, whole input only |
| [Whole-array NaN replacement](../tests/trials/primitive-basis/skip-minimum.mojj) | `numpy.nanmin` | Nonempty Float64 input without signaling NaNs, no axis |
| `(plus bind 0) of sum of (unequal bind 0) of ravel` | `numpy.count_nonzero` | Bool, Int64, Float64, whole input only |
| `numpy.logical_not of numpy.any of numpy.logical_not` | `numpy.all` | Bool, Int64, Float64, same optional axis |
| `numpy.sum of numpy.logical_not of numpy.logical_not` | `numpy.count_nonzero` | Bool, Int64, Float64, same optional axis |
| `(behead minus curtail) rank 1` | `numpy.diff` | Nonempty Float64 array. Int64 keeps checked subtraction. |
| `(behead numpy.subtract curtail) rank 1` | `numpy.diff` | Nonempty Float64 or Int64 array |
| `(behead unequal curtail) rank 1` | `numpy.diff` | Nonempty Bool array |
| `numpy.sum of halve of (behead plus curtail)` | `numpy.trapezoid` | Finite Float64 vector, no axis |
| `numpy.cumsum of halve of (behead plus curtail)` | `scipy.integrate.cumulative_trapezoid` | Nonempty finite Float64 vector, no axis |
| `(0 bind gather) of (1 bind take)` | `head` | Any valid array, including scalars |
| `(0 bind gather) of (_1 bind take)` | `tail` | Any valid array, including scalars |
| `ravel of laminate` | `ravel` | Nonscalar array |
| `(less nor greater) and (and bind ((less bind _) or (0 bind less)))` | `equal` | Agreeing prefix shapes, including empty arrays. NaNs never compare equal. |
| `(less nor greater) and (and bind ((less bind _) or (__ bind less)))` | `equal` | Agreeing prefix shapes, including empty arrays. NaNs never compare equal. |
| `append rank _1` | `stitch` | Nonempty inputs with agreeing frames and a representable padded result. A scalar pair goes straight to `append`. |
| `append bind asItem` | `laminate` | Two arguments with valid storage. `asItem` expands to the conditional reshape above. |
| [`shape reshape (backwardSites gather ravel)`](../tests/trials/primitive-basis/reverse-leading.mojj) | `reverse` | Leading axis, one Int64 index per atom |
| `shape reshape (reverse of ravel)` | `numpy.flip` | Bool, Int64, Float64, all axes |
| `(numpy.add insert) of (append bind 0) of ((plus bind 0) of ravel)` | `numpy.sum` | Bool, Int64, flattened |
| `(numpy.multiply insert) of (append bind 1) of ((plus bind 0) of ravel)` | `numpy.prod` | Bool, Int64, flattened |
| [`(integerSum prefix) of ravel`](../tests/trials/primitive-basis/scan-reductions.md) | `numpy.cumsum` | Bool, Int64, flattened |
| [`(integerProduct prefix) of ravel`](../tests/trials/primitive-basis/scan-reductions.md) | `numpy.cumprod` | Bool, Int64, flattened |

The [itemization trial](../tests/trials/primitive-basis/assemble-items.mojj)
adds a leading axis of length one, then flattens the result. Adding the
axis cannot change the order or number of atoms. For a well-formed array
the compiler skips that intermediate copy. Scalars retain the written
storage conversion, and malformed nouns retain the original shape checks.
With two arguments, `laminate` still combines both inputs before flattening.

[The structural proof](../tests/trials/lean-rewrite-checks/README.md)
establishes the same observation for arbitrary payloads in the S/K model.
[Native checks](../tests/test_recipes.mojo) test the compiler separately,
including NaN bits and the cases that require the written evaluation.

The compiler can select the first or last item without gathering it
again after the take. It checks storage first. On a malformed scalar,
the native word can copy the atom while the written take rejects its
storage. The compiler runs the written phrase in that case.

To reverse the leading items of a matrix, negate only its first
dimension before generating the index grid. For a two-by-three matrix,
`iota _2 3` places row `3 4 5` before row `0 1 2`. The
[general phrase](../tests/trials/primitive-basis/reverse-leading.mojj)
also works on scalars and empty arrays. The compiler can use `reverse`
directly and skip the grid. If the indices would exceed the Int byte
limit, or the input storage is malformed, each expression keeps its own
behavior. In particular, a Bool payload may fit where Int64 indices would
overflow. The all-axis flip recipe reverses flattened atoms instead.

The [copy recipe](../tests/trials/primitive-basis/copy-gather.md) turns
counts into source positions. For counts `2 0 1`, the inclusive sums are
`2 2 3`. At output positions `0 1 2`, the numbers of runs already finished
are `0 0 2`. Gather those rows. With one nonnegative Int64 count per leading
item and representable intermediate sizes, native `copy` can emit the rows
directly. The [table proof](../tests/trials/lean-rewrite-checks/CopyTable.lean)
connects the signed column sums to the loop over rows and repetitions.
The [size proof](../tests/trials/lean-rewrite-checks/CopyCapacity.lean)
checks the count and table limits even when the source has no columns.

The maximum recipe negates both arguments, picks the minimum and
negates the result. Giving the two projections names makes their roles clear.

<pre data-mojj="mojj"><code><em>negativeLeft</em> <em>is</em> <strong>numpy.negative</strong> <ins>of</ins> <strong>left</strong>
<em>negativeRight</em> <em>is</em> <strong>numpy.negative</strong> <ins>of</ins> <strong>right</strong>
<em>larger</em> <em>is</em> <strong>numpy.negative</strong> <ins>of</ins> (<em>negativeLeft</em> <strong>numpy.minimum</strong> <em>negativeRight</em>)
<em>1.0</em> <em>4.0</em> <em>larger</em> <em>2.0</em></code></pre>

The answer is `2.0 4.0`. With two Float64 nouns and compatible trailing
dimensions, the compiler can call `numpy.maximum` for the entire phrase.
If the kernel rejects the inputs, the written phrase supplies the result
or error. The [position proof](../tests/trials/lean-rewrite-checks/BroadcastPaths.lean)
connects the bit identity to the source positions visited by the modeled
broadcast loops. The [trial](../tests/trials/primitive-basis/maximum-minimum.mojj)
also exercises the two argument orders and empty results.

The two-argument [insertion phrase](../tests/trials/primitive-basis/insertion.md)
counts how many rows precede each key. Read it from the right.

<pre data-mojj="mojj"><code><em>insertion</em> <em>is</em> (<strong>plus</strong> <ins>insert</ins>) <ins>of</ins> (<strong>plus</strong> <ins>bind</ins> <em>0</em>) <ins>of</ins> (<strong>less</strong> <ins>insert</ins>)
<em>2</em> <em>2</em> <em>7</em> <em>insertion</em> <em>1</em> <em>2</em> <em>3</em> <em>9</em></code></pre>

Compare every row with every key, add zero to turn the Booleans into
integers, then sum each column. The answer is `0 0 2 3`. On an ascending
Int64 vector with Int64 keys, each column starts with all its true entries.
The compiler can locate that boundary with `numpy.searchsorted` and skip the
comparison table. It checks the rows in one pass first. On unsorted rows
the count still makes sense, so Mojj evaluates the written phrase.
The [proof](../tests/trials/copy-search-proof/Insertion.lean) relates binary
search to counting and proves that the adjacent-order check suffices
for every integer key. The [Int64 table proof](../tests/trials/copy-search-proof/InsertionTable.lean)
checks row-major offsets, signed additions and search midpoints for the
whole key frame. A [binary64 model](../tests/trials/lean-rewrite-checks/FloatInsertion.lean)
checks the order separately for NaNs last and tied zeros. The compiler
only substitutes the Int64 case. These proofs model the operations by hand.

The [truth recipes](../tests/trials/primitive-basis/truth-reductions.mojj)
use De Morgan’s laws. A lane contains a true value exactly when its
negation does not consist entirely of true values. Negating twice
converts each atom to a Bool, which the sum counts as zero or one.
Both signs of zero are false. NaNs are true. For an empty lane, any is
false, all is true and the count is zero. The [lane proofs](../tests/trials/lean-rewrite-checks/TruthReductions.lean)
cover every finite lane under a total truth test.

Put the axis on the reduction inside the phrase. For example,
`numpy.logical_not of numpy.all axis 0 of numpy.logical_not` gives
`numpy.any axis 0`. For an explicit axis on an empty Bool array,
the count recipe retains the written sum's output size checks.

For a [wrapping sum or product](../tests/trials/primitive-basis/scan-reductions.md),
ravel the argument, widen Bool by adding zero, append the identity and
reduce from the right. Apply that phrase to each nonempty prefix for a
running total or product. The compiler can use one left-to-right pass
on Bool or Int64 atoms because [both operations are associative modulo
2⁶⁴](../tests/trials/lean-rewrite-checks/SeededScans.lean). Float64
keeps the original order. These four recipes flatten the entire input.

Negation reverses order, including the tie between the two signs of
zero. To find a maximum, negate the inputs, take the minimum and negate
the result. Use `numpy.nanmin` in the middle to skip NaNs. When every
atom in a lane is a NaN, both versions keep the first payload. They
quiet it only if the lane has more than one atom. [Lean checks these
laws](../tests/trials/lean-rewrite-checks/Extrema.lean) for any finite
lane in the bit model. The [native tests](../tests/test_extrema_bodies.mojo)
also cover empty axes, malformed inputs and Bool rejection at negation.

For [whole-array `numpy.nanmin`](../tests/trials/primitive-basis/skip-minimum.mojj),
we can use ordinary minimum twice.

<pre data-mojj="mojj"><code><em>replaceNaN</em> <em>is</em> (<strong>numpy.isnan</strong> <strong>gather</strong> (<strong>append</strong> <ins>bind</ins> <em>_</em>)) <ins>rank</ins> <em>0</em>
<em>leastNumber</em> <em>is</em> <strong>numpy.min</strong> <ins>of</ins> <em>replaceNaN</em>
<em>onlyNaNs</em> <em>is</em> <strong>numpy.all</strong> <ins>of</ins> <strong>numpy.isnan</strong>
<em>skipMinimum</em> <em>is</em> (<em>onlyNaNs</em> <strong>gather</strong> (<em>leastNumber</em> <strong>append</strong> <strong>numpy.min</strong>)) <ins>of</ins> <strong>ravel</strong></code></pre>

Flatten first so the predicates see a vector even when the source has
more than 64 dimensions. At rank zero, append positive infinity (`_`) to each atom. The NaN bit
picks either the atom or that infinity. A real infinity may itself be
the least number, so test the original atoms to decide when to keep the
first NaN. The [bit model](../tests/trials/lean-rewrite-checks/SkipMinimum.lean)
checks this choice. It leaves floating-point exception flags to the
[status probe](../tests/trials/primitive-basis/predicate-status/minimum.mojo).
Ordinary minimum can stop at the first quiet NaN and miss a later
signaling NaN. The name keeps the native scan for signaling inputs,
empty inputs and any explicit or inherited axis. In the reverse
direction, a signaling NaN keeps the written reductions so that the
compiler preserves their exception flags. Selecting an axis on any
of the three reductions also prevents this substitution.

For [peak-to-peak range](../tests/trials/primitive-basis/scan-reductions.md),
`numpy.max axis _1 minus numpy.min axis _1` finds both extrema in one
pass per row. Both extrema propagate the first NaN in lane order, so the
range can stop there. Different signed axis values, including an omitted
axis on just one arm, leave the fork intact. The [range proof](../tests/trials/lean-rewrite-checks/Range.lean)
covers nonempty lanes under four assumptions about seeding the extrema
and subtracting NaNs. [Native checks](../tests/numpy/ptp/replay.mojo) sample
those assumptions across every sign and exponent combination.

For the standard deviation recipe,
`numpy.sqrt of numpy.var axis _1` takes the standard deviation along the
last axis. The implementation takes each square root as it finishes that
lane, so it can skip building an intermediate variance array. The
[statistics checks](../tests/numpy/statistics/checks.mojo) compare the
bits with a separate square root of the variance.

The guard matters. On a Bool the sigmoid phrase fails at negation, which
accepts Int64 or Float64. The native sigmoid would report a different error.
The optimizer keeps the written evaluation on those inputs. It also keeps
the original rank, description and meaning at the other valence.
[CLI inspection](CLI.md#find-a-checked-implementation) shows the applicable
domain without running the expression.

A comparison may accept an input that a named classifier rejects.
For example, an empty Float64 array can have a stride that fits the Bool
result but overflows when measured in Float64 bytes. In that case
`equal bind _` keeps its written evaluation. So does
`numpy.any of (equal bind _)`, even though the compiler can ordinarily
combine the two steps and skip the mask. With two arguments
`unequal reflex` still swaps the inputs.

The [classifier and sigmoid examples](../tests/trials/primitive-basis/scientific-recipes.mojj)
and [standard deviation examples](../tests/trials/primitive-basis/shared-scalars.mojj)
check spellings and displayed results. Because the optimizer can recognize
both sides, [native comparisons](../tests/test_recipes.mojo) also execute
the written tree with `optimize=False` to check dtype, shape, atom bits and
errors. A [Lean model](../tests/trials/lean-rewrite-checks/FloatPredicates.lean)
checks the finite and signed infinity identities across all binary64 bit patterns.
The [comparison](../tests/trials/lean-rewrite-checks/ComparisonBodies.lean)
and [infinity](../tests/trials/lean-rewrite-checks/InfinityLaw.lean)
models cover the corresponding equality tests.
It assumes the encoding and Boolean operations. The matcher, array traversal
and implementation of `exp` remain outside the proof.

### When the order of a sum matters

Two [sampled-data trials](../tests/trials/primitive-basis/sampled.md)
share the same definition of a unit-width trapezoid.

```text
panels is halve of (behead plus curtail)
totalArea is numpy.sum of panels
cumulativeArea is numpy.cumsum of panels
```

Each panel averages neighboring heights. The total uses a pairwise summation algorithm,
while the running total adds them from left to right. With the trial's
cancellation example, the total is `4.0` and the last running total is
`0.0`. Replacing one by the other would change the result.

On a finite Float64 vector the compiler can stream the panels into
`numpy.trapezoid` or `scipy.integrate.cumulative_trapezoid`. For an empty
vector only the total qualifies. The written cumulative phrase returns
an empty vector where the native word would raise an error. On matrices
the written fork pairs rows and the native words pair columns, so both
phrases keep their written behavior. An explicit axis disables either
substitution.

A [Lean model](../tests/trials/lean-rewrite-checks/Panels.lean) checks
the order of the panel operands and the prefix additions. It assumes
that multiplication by one preserves each rounded adjacent sum and
that halving it agrees with division by two.

Run these [numerical trials](../tests/trials/primitive-basis/README.md#ordering-float64-and-numerical-methods)
one file at a time. Here `--exact` compares the results in each example
by dtype, shape and atom bits. Adding `--reference` also compares the
execution of each expression with optimization disabled.

```sh
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/sampled.mojj
```

## How much can fixed inline substitution remove?

Suppose a single replacement has to fit wherever a primitive fits. Put
the original verb under 16 compositions. A deeper replacement now exceeds
the parser limit, so only a depth-zero verb can work. Compare those verbs
on rank, errors, shape, dtype and numeric results. Across 3,042 calls,
all 59 dyadic arms separated and the 132 monadic arms formed 125 groups.
Three groups contain free projections. That requires 181 paid arms.
Six shorter spellings for direct monadic calls attain that count on the
fixtures. A rank-65 Float64 singleton separates bare `numpy.average`
from `numpy.mean` even without an axis. Requiring rejected
derivatives to stay rejected raises it to **183 of 187 paid primitive
arms**. Among two pairs of identity verbs, `plus` and `numpy.positive`
support differentiation while `numpy.real` and `numpy.conjugate` do not.
The four SciPy substitutions still match on the fixtures, including
five axis suffixes and the rejected derivatives. Preserving public
descriptions requires all 187. Named implementations
and rewrites of a surrounding phrase have different constraints.
See the [witnesses and counting
rules](../tests/trials/primitive-basis/phrase-ledger/README.md#a-lower-bound-for-all-primitive-arms).

## Trial corpus

The [primitive-basis trials](../tests/trials/primitive-basis/README.md) hold runnable Mojj phrases, native index sweeps, and census data for the array side of this study.

- [shape-lower-bound.md](../tests/trials/primitive-basis/shape-lower-bound.md) — SPUC closure, ravel invariant, and why monadic `tally` sits outside it.
- [inventory.md](../tests/trials/primitive-basis/inventory.md) — [inventory census](../tests/trials/primitive-basis/README.md#inventory-census) with `derived`, `native-only`, `trial-linked`, or `open` status per row.
- [derivation-backlog.md](../tests/trials/primitive-basis/derivation-backlog.md) — gather–shape targets; permutation and flip surface, proven rows vs stubs.

Checked-in gather proofs beyond rank-two transpose (above): [transpose-rank3.mojj](../tests/trials/primitive-basis/transpose-rank3.mojj) (full axis reverse; exhaust [transpose-rank3.mojo](../tests/trials/primitive-basis/transpose-rank3.mojo)), [rot90.mojj](../tests/trials/primitive-basis/rot90.mojj) (rank-2 k=1 as `numpy.transpose` composed with `numpy.fliplr`), [reverse-1d.mojj](../tests/trials/primitive-basis/reverse-1d.mojj) (1-D mirror index). [take-vs-gather.mojj](../tests/trials/primitive-basis/take-vs-gather.mojj) applies the rank-two transpose indices with `numpy.take` and with `gather ravel`. Evaluate every `*.mojj` trial with `pixi run test-primitive-basis-mojj`.
