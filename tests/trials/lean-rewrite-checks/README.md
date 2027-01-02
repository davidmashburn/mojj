# Lean rewrite-check pilot

This implements the first experiment in `origin/project-planning:plans/lean-rewrite-checks.md`: check **actual Mojj polynomial extractor output**, not a manually supplied identity. It depends on the separately implemented `mojj.polynomial` trial. Nothing here changes ordinary Mojj evaluation or adds Lean to Mojj's runtime dependencies.

## Check the standalone models

From the repository root, run

```sh
python3 -B tests/trials/lean-rewrite-checks/test_models.py
python3 -B tests/trials/lean-rewrite-checks/check_models.py
```

The second command compiles the top-level Lean files here and in
[`copy-interval-proof`](../copy-interval-proof) and
[`copy-search-proof`](../copy-search-proof). It checks the pinned version,
orders local imports, writes build products to a temporary directory and
treats warnings as errors. Set `LEAN` to select a compatible executable.

Each model declares its checks with `#print axioms`. The runner checks
the names and order of the reports and allows only `propext`, `Quot.sound`
and `Classical.choice`. The polynomial support module can omit reports.
This checks the named results in their Lean models. Correspondence with
the Mojo implementation and generated experiments such as the polynomial
check below require separate evidence.

## Run the polynomial experiment

Install the Lean toolchain named in [lean-toolchain](lean-toolchain) with Elan, then run from the repository root:

```sh
pixi run python tests/trials/lean-rewrite-checks/check_polynomial.py
```

The script uses its own directory as Lean's working directory, selecting **Lean 4.36.0**. It uses only Lean's bundled `Std` library and Python's standard library; there is no mathlib or Lake dependency. Mojo remains pinned by the repository's `pixi.toml`.

To retain a successful run's exported pairs, generated standalone Lean file, and axiom/checker report:

```sh
pixi run python tests/trials/lean-rewrite-checks/check_polynomial.py \
  --record tests/trials/lean-rewrite-checks/checked
```

Recheck the recorded equations independently:

```sh
cd tests/trials/lean-rewrite-checks
lean checked/Checked.lean
```

The native regression checks remain separate:

```sh
pixi run mojo run --fp-mode contract=off -I src tests/trials/polynomial/test_polynomial.mojo
```

## What is checked

[export_polynomial.mojo](export_polynomial.mojo) calls Mojj's parser in session mode and serializes the authored, recognized noun tree **before** invoking coefficient extraction. It then moves that same `Syntax` into the real `_Expansion.noun` extractor and checks its result against the public `CheckedPolynomial` API. The tree exporter never consults coefficients or extraction helpers. This is intentionally coupled to the private parser/extractor APIs so the correspondence boundary stays small and inspectable.

The JSON artifact contains the original source, selected variable, ordered tree, ascending coefficients, and original byte positions. The bounded vocabulary is:

| Authored Mojj node | Export | Lean interpretation |
| --- | --- | --- |
| `NAME` | `variable`, original name | Input `x`, only after checking the name equals the selected variable |
| Scalar integer `LITERAL` | `integer`, exact Int64 value | Mathematical `Int` literal |
| `DYAD` with `PLUS` | `add`, `left = node.b`, `right = node.c` | Integer addition |
| `DYAD` with `MINUS` | `subtract`, same operand order | Integer subtraction |
| `DYAD` with `TIMES` | `multiply`, same operand order | Integer multiplication |
| `MONAD` with `SQUARE` | `square`, `argument = node.b` | Argument multiplied by itself |

Unknown nodes/operators, nonscalar or real literals, and additional variables fail export. The Python decoder additionally rejects unknown/missing/extra fields, duplicate JSON keys, mismatched variable identities, invalid positions, excessive trees, and empty/noninteger/out-of-range/noncanonical coefficient vectors. It does not interpolate artifact text into executable Lean code: validated constructors and integer literals generate the theorem.

[PolynomialModel.lean](PolynomialModel.lean) evaluates the original tree recursively and interprets the coefficient vector independently as `c₀ + x * (c₁ + x * (...))`. For each exported pair, the generated theorem states:

```lean
theorem fixtureN (x : Int) :
    evalTree x fixtureN_tree = evalCoefficients x fixtureN_coefficients := by
  simp [fixtureN_tree, fixtureN_coefficients, evalTree, evalCoefficients] <;> grind
```

This quantifies over **every mathematical integer**, rather than testing finitely many input values. Ten independently written fixtures check the parser/exporter mapping as well as coefficients: difference of squares, three asymmetric subtractions, square spelling, a quadratic, complete cancellation, zero, a negative literal, and a variable named `z`. The first source is `((x + 1) * (x + 1)) - (x * x)` and its actual coefficients are `[1, 2]`.

The harness deliberately changes that vector to `[1, 3]` and swaps the operands in `7 - (3 * x)` while retaining `[7, -3]`. Both generated equations must fail in the proof tactic; an unrelated syntax/import failure does not count as rejection. Six schema/identity controls, duplicate keys, and a proof containing `sorry` supply eight more rejection controls. Every successful theorem's axiom report is inspected; only `propext`, `Classical.choice`, and `Quot.sound` are permitted. `sorryAx`, custom assumptions, missing reports, and other diagnostics fail the check.

## Evidence and limits

The retained [artifacts](checked/artifacts.jsonl), [theorems](checked/Checked.lean), and [results](checked/results.json) belong to one successful run. The report identifies toolchains, the Git base, hashes of relevant dirty or tracked sources, axiom reports, and intentional proof failures. The harness refuses to record success if these source files change during checking. Generated false-law controls are temporary and are not part of `Checked.lean`.

The native polynomial acceptance trial was also run successfully; its record is [native-check.txt](checked/native-check.txt). It checks recognition, canonicalization, reuse, differentiation, degree/allocation bounds, checked arithmetic, diagnostics, preserved ordinary evaluation/description, and the separate Float64 numerical contract. The compiler emitted three unreachable-code warnings from existing compile-time rejection paths in `strings.mojo`.

The proof establishes each **exported tree/vector equation**. It does not prove the parser, exporter, JSON decoder, or all future extractor outputs correct. Independently specified mapping fixtures and review of the table above provide a tested connection to the source phrase, not a formal semantics proof of Mojj. The pilot supports noun expressions in this small vocabulary; the extractor's more general verb/composition/train forms are outside it.

The equations use mathematical integers. Native tests separately cover selected
Int64 overflow, Float64 rounding, errors and allocation limits. The integrated
replay passed all ten proofs, ten rejection controls and the native polynomial
trial. Full core, demo and package-smoke results are tracked with the
implementation. The [rank-two transpose pilot](../lean-transpose/README.md)
checks coordinate and offset laws for a separate phrase.

## Grouping repeated compositions

A modifier can build `f of f` and then double the result again.
[RepeatMiss.lean](RepeatMiss.lean) checks when the compiler can reuse
a failed lookup at that join. Once both edge windows of `f` are full,
doubling preserves fullness. Every candidate accepted at the next join
was already available at the previous one. The converse can fail when
the depth cutoff hides a stage. Three small examples show a match, a
hidden match and a counterexample without the fullness condition.

The result applies to arbitrary binary composition trees, window sizes
and depth cutoffs in [RecipeSpan.lean](RecipeSpan.lean). It covers a
matcher miss. The compiler also skips some joins after exceeding its
node budget. That choice can forgo an optimization. The model does
not cover allocation, rollback, candidate priority or native code.
[check_spans.mojo](check_spans.mojo) separately compares cached grouping
with visiting each join on four shared expressions and checks rollback
with one fewer node than a match requires.

## Float64 extrema

[PairMinimum.lean](PairMinimum.lean) proves that two `copysign` calls restore
the original bits, then shows that [reducing each ordered pair](../primitive-basis/pair-min.mojj)
returns the same bits as dyadic minimum for every pair of binary64 encodings.
It assumes aligned broadcast indices, ordered append and the modeled numeric
minimum. Exception flags are outside the model. A reduction can stop at a left
NaN before a right signaling NaN raises invalid.

[StrictMaximum.lean](StrictMaximum.lean) proves that reversing the order
before and after ordinary minimum gives ordinary maximum. Subtracting
from −1 keeps every intermediate in Int64 range. Flipping the Float64
sign bit preserves the right operand on ties and unordered comparisons,
including the full bits of a signaling NaN. The model starts after type
promotion and excludes exception flags and array agreement.

[SignedMinimum.lean](SignedMinimum.lean) proves that [two right folds](../primitive-basis/signed-minimum.mojj)
give the bit pattern of the native minimum model for every nonempty list
of binary64 values without NaNs. One fold selects the least value, the
other its sign. The proof accounts for both singleton preservation and
the positive-infinity seed on longer lists. Signed zeros and infinities
are included. The [runtime probe](../primitive-basis/predicate-status/minimum_fold.mojo)
checks exception flags and the native fallback for NaNs separately.

Run the independent bit-vector proof from this directory with `lean Extrema.lean`.
It models the original scalar comparison and tie rules from
[`numpy_arrays.mojo`](../../../src/mojj/numpy_arrays.mojo). The proof covers all
pairs of 64-bit inputs, assuming negation flips the sign bit and comparisons
follow the modeled order. It does not verify code generation or broadcasting.
The [maximum replay](../../numpy/maximum/replay.mojo) checks those operations
on a 16 by 16 broadcast, including subnormals, signed zeros and signaling NaNs.

The same file proves `maximum_reduction_from_minimum` and
`nanmaximum_reduction_from_nanminimum` by induction over lane order.
Negating the inputs and the minimum gives the maximum, including the
seed, signed-zero ties and both NaN policies. An empty lane has no
result. A singleton retains its exact bits. For longer lanes, ordinary
extrema quiet the first NaN and skipping extrema quiet it only when
no number occurs. [Executable checks](../../test_extrema_bodies.mojo)
cover axis selection and storage, which the list model takes as given.

[SkipMinimum.lean](SkipMinimum.lean) reuses those scans to derive
`nanminimumReduction` from ordinary minimum. Use the original input
when every atom is a NaN. Otherwise replace NaNs with positive infinity
before reducing. The proof shows that a numeric accumulator stays numeric
and that a step with positive infinity preserves all its bits. It covers
every list of binary64 encodings, including the empty list. The [native
probe](../primitive-basis/predicate-status/minimum.mojo) separately checks
floating-point flags, which are outside the model.

[Broadcast.lean](Broadcast.lean) lifts the pair identity to dense arrays of
arbitrary shapes. It aligns trailing axes, checks compatibility, proves
both flat source indices are in bounds and shows that applying the three
negations gives the same result as the direct maximum. Both expressions
reject the same incompatible shapes. The theorem uses natural extents,
including zero, and represents each array by its shape and a reader
defined only at valid positions.

[BroadcastRuns.lean](BroadcastRuns.lean) checks the two stride tests that
allow adjacent axes to share one loop. Removing singleton axes and merging
eligible runs preserves the ordered sequence of source index pairs,
including repeated reads from zero strides. The repeated merge proof
assumes a nonempty result. Empty outputs skip stride construction in Mojo.

[BroadcastTrace.lean](BroadcastTrace.lean) connects these models. Starting
from unit strides, the merged nested loops visit exactly the logical
source offsets in row-major order. Both indices of every visit stay in
bounds.

[BroadcastCarry.lean](BroadcastCarry.lean) models advancing the pair of
source offsets between runs. It subtracts each exhausted axis's contribution,
resets that coordinate, and increments the next available one. The last
carry restores the starting offsets. [BroadcastLoop.lean](BroadcastLoop.lean)
shows why the innermost strides can only be `(0,1)`, `(1,0)` or `(1,1)`.
It proves that the three loop bodies plus that carry emit exactly the
logical sequence, using the output element count to determine the run count.

[BroadcastPaths.lean](BroadcastPaths.lean) includes the shortcuts for
scalars, equal shapes, empty outputs and one-element outputs. The resulting
plan visits only valid source positions for compatible shapes. At each
position the direct maximum has the same bits as the written minimum with
three sign reversals. All these proofs use natural-number indices. They
leave machine overflow, allocation, validation and the correspondence
between the model and compiled Mojo to separate checks.

## Checked arithmetic and signed ordering

Run `lean CheckedAddition.lean` here to check the arithmetic in the
[constructive addition trial](../primitive-basis/constructive/arrays.sk).
Each bit emits a sum and passes a carry to the next higher position. The
proof relates those two Boolean formulas to Lean's verified ripple adder
and shows that discarding the final carry gives addition modulo the word
size. For Int64 the guard rejects exactly the sums outside the signed range.
Successful results equal the mathematical signed sum.

Complementing the right operand and starting with a carry of one gives
subtraction. The proof covers modular subtraction at every width and both
signed overflow directions at 64 bits. It checks that negation and decrement
reject exactly `Int.MIN`. For `Int.MIN - Int.MIN` the subtraction succeeds
because the circuit never needs a representable positive `-Int.MIN` first.

For signed ordering, different signs make the negative input smaller.
With equal signs the difference fits, so its sign determines the order.
The proof checks all six comparisons and both min and max selectors at
every bit width, including pairs whose difference would overflow. It
derives inequality by testing strict order in both directions.

This model starts with two equal-width bit vectors. The
[linked proofs](#what-the-compiled-words-compute) connect those vectors
to the lists of bits in the compiled S/K expressions. The executable
trial compares the Python reducer with native Mojj on finite fixtures.

[ComplementAddition.lean](ComplementAddition.lean) connects the same
carry circuit to a second way of adding signed integers. Reflect the
left operand with `c(x) = -1 - x`, subtract the right operand, then
reflect the result. Reflection exchanges the ends of the signed range.
It always fits on a valid input, and the middle subtraction fits exactly
when the sum does. The theorem `complementAdd_eq_circuit` compares both
values and overflow for all pairs of 64-bit words. It covers integer
arithmetic only. Promotion, agreement and floating-point behavior have
separate evaluator tests.

## Signed binary text

[BinaryText.lean](BinaryText.lean) models the [S/K text operations](../primitive-basis/constructive/README.md#signed-binary-text)
as lists of Booleans. `int64Text_canonical` gives the signed ASCII
representation for every Int64, and `CanonicalText.unique` establishes
uniqueness. The proof follows the low-first subtraction circuit through
unsigned magnitude, trimming, reversal and byte construction. In particular,
the magnitude of the minimum input has 64 digits. The model does not
evaluate the linked combinator graph or check native string allocation.

With the pinned toolchain, run these commands in this directory.

```sh
work=$(mktemp -d)
lean -DwarningAsError=true -o "$work/CheckedAddition.olean" CheckedAddition.lean
LEAN_PATH="$work" lean -DwarningAsError=true BinaryText.lean
rm "$work/CheckedAddition.olean"
rmdir "$work"
```

## Run-boundary Int64 multiplication

Run `lean RunProduct.lean` here with the pinned Lean 4.36.0 toolchain.
The shared loop models `multiplyChoice`, `multiplyStep`, `multiplyBody`
and `wrapMultiply` in the
[constructive trial](../primitive-basis/constructive/arrays.sk): visit the
multiplier's bits least significant first, subtract the current multiplicand
weight on a 0 → 1 transition, add it on a 1 → 0 transition, and double the
weight after each bit. Reaching the list's end returns the current total.

A generic list induction proves the exact integer invariant. Starting from
zero with a preceding zero bit, the result after `n` bits is the positional
product minus `x * 2^n` when the final bit is one. A separate induction shows
that interpreting the same loop in `BitVec width` wraps every intermediate
addition and subtraction. At `n = width` the omitted closing term is zero
modulo `2^width`, proving the modular product for every input bit pattern.
The 64-bit corollaries also state the signed modular result and explicitly
cover an `Int.MIN` multiplicand; no representable absolute value or positive
negation of either operand is required.

The file uses only `Init` and prints the main theorems' axioms. They use only
Lean's standard `propext`, `Quot.sound` and, in the general product
corollaries, `Classical.choice`; there are no proof holes or custom axioms. This
proves the arithmetic model for a list of exactly 64 Boolean digits. It does
not prove the SK translation, lazy fixed-point evaluation, Scott-list or
Int64 serialization, ripple implementation, shapes, dtypes, or resource
bounds. In particular, connecting SK's potentially longer shifted list and
64-bit output to the model's wrapped doubling remains an implementation
boundary checked by the executable constructive trial, not this theorem.

[CheckedProduct.lean](CheckedProduct.lean) reuses the same recurrence
for checked multiplication. It widens the multiplicand to 128 bits.
The multiplier keeps its 64 digits, so the omitted closing term supplies
the signed correction for a negative multiplier. The widened result
equals the mathematical product. Keeping its low half succeeds exactly
when extending that half by its sign recovers the full product. The
proof checks acceptance, rejection and the returned integer, including
`Int.MIN * 1` and `Int.MIN * -1`. The same implementation boundaries
apply to the 128-bit loop and the high-bit test.

```sh
(
  set -e
  work=$(mktemp -d)
  export LEAN_PATH="$work"
  lean -DwarningAsError=true -o "$work/RunProduct.olean" RunProduct.lean
  lean -DwarningAsError=true -o "$work/CheckedProduct.olean" CheckedProduct.lean
  lean -DwarningAsError=true WrapProduct.lean
  unlink "$work/CheckedProduct.olean"
  unlink "$work/RunProduct.olean"
  rmdir "$work"
)
```

### Multiplying broadcast pairs

[WrapProduct.lean](WrapProduct.lean) begins with the pairs of atoms
that broadcasting supplies. For Int64, a checked product either fits
the signed range or fails. The proof connects that range test to
`CheckedProduct` above. If any pair fails, retrying **all** pairs with
64-bit wraparound gives the same list as wrapping from the start.
This covers overflow at any position, including after a successful
prefix.

A mask contributes zero or one in mixed products. Multiplying by either
always fits, even at the smallest signed integer. Two masks keep their
Boolean type and use `and`, built from `less` and one. The theorem
`typed_reference_eq_native` checks these cases for every finite list of
pairs. Float64 uses a single shared atom operation in both evaluations.
[BroadcastProductPaths.lean](BroadcastProductPaths.lean) supplies the
pairs from the [broadcast plan](BroadcastPaths.lean). For compatible
shapes it proves that each typed result agrees with independent flat
enumeration, even if the two input readers differ outside their buffers.
A checked integer pass fails exactly when some logical output position
overflows. Zero-sized outputs read no pairs. The model uses natural
indices and assumes valid inputs. Floating-point machine behavior and
the correspondence to the Mojo evaluator remain separate checks.

[WrapLinear](WrapLinear.lean) applies the same retry rule to addition
and subtraction. Checked addition uses the complement construction.
Subtraction reuses [Difference](Difference.lean). A single overflow
discards the entire checked prefix, even when only one input is an
integer array and the other is a mask. Two masks add by OR, expressed
as NAND of their negations. Subtracting two masks is an error.

[BroadcastLinearPaths](BroadcastLinearPaths.lean) lifts these results to
compatible shapes with valid buffers and unbounded indices. Both sides
use the same floating-point operation, so the proof covers which pairs
reach that operation. Machine rounding and status flags need separate tests.

## Binary64 classification

[ComparisonBodies](ComparisonBodies.lean) derives inclusive order,
inequality, NaN and zero tests for Bool, integers and binary64. The model
uses a symmetric relative tolerance with an arbitrary nonnegative bound.
It does not verify the rounding of the tolerance product or exception
flags. The [native probe](../primitive-basis/predicate-status/check.mojo)
observes flags separately.

[PairedGates](PairedGates.lean) derives AND, NAND, OR and NOR from
less-than and one. The proof lifts each truth table over an ordered list
of pairs and preserves the first conversion error. It assumes the same
pairing and conversion on both sides. The [Mojo tests](../../test_dyadic_bodies.mojo)
exercise those boundaries, including invalid inputs paired with empty arrays.

[InfinityLaw](InfinityLaw.lean) checks equality with `_` and `__` against
an independent decode of the Float64 exponent, fraction and sign. It proves
both comparisons, their disjunction and the finite test for every bit
pattern, including signed zeros and signaling NaNs. The comparison model
allows any nonnegative tolerance bound because infinities bypass tolerance.
The result assumes faithful bit operations and leaves coercion, array
metadata and exception behavior to executable tests.

[EqualityFromLess](EqualityFromLess.lean) checks equality using strict
comparisons. Each operand must be below positive infinity or above
zero. The bit zero becomes integer zero against an integer and positive
zero against a float. The proof also checks that using negative infinity
in place of zero gives the same guard.
If neither operand is less than the other, the two then compare equal.
The proof covers every pair of Float64 encodings, exact integer pairs
and mixed pairs with a common conversion that never returns NaN. It
needs no transitivity of tolerant equality. The list result assumes
the same pairs have already been selected.

[MaskRecognition](MaskRecognition.lean) allows each part of a classifier
to be named or written out. For example, `numpy.isposinf or (equal bind __)`
can stand for infinity inside a finite test. The right bound can also be
`negate _`. [TypedNegation](TypedNegation.lean) identifies this sign flip
with negative infinity. Structural induction proves
that each successful match preserves the Boolean for every Float64 bit
pattern. This also preserves mapping, any, all and counts on lists.
The model rejects reversed operands, gated code and unknown nodes. It
assumes the parser supplies the modeled tree and leaves storage, axes,
exception flags and the actual matcher to executable tests.

[TypedNegation](TypedNegation.lean) checks two ways to negate a number.
Int64 multiplication by negative one wraps just like subtraction from
zero, even at the smallest Int64. Flipping the Float64 sign preserves
every magnitude bit, including NaN payloads. To read the sign, compare
integers and bits with zero. For floats, copy the sign onto one first.
The model proves these laws for every encoding and lifts them to lists.
It assumes a common shape and leaves dtype dispatch, native operations
and exception flags to executable tests.

[NegateCopysign](NegateCopysign.lean) builds ordinary Float64 negation
from copying signs and subtracting a signed unit from zero. It assumes
only the two exact outcomes of that subtraction. The proof checks
every Float64 encoding, including signed zeros and NaNs. For Int64 it
checks that subtraction from zero fails exactly at the smallest integer.
It also checks Bool promotion and the naming of the overflow error.

[GatherAbsolute](GatherAbsolute.lean) turns a negative bit into an index
in `[1, -1]` and checks the index before multiplying. The resulting
product equals wrapping magnitude for every Int64, including the smallest.
Bool uses the identity and Float64 copies a positive sign. The pointwise
proof assumes that the array shape is preserved.

[Absolute](Absolute.lean) verifies a second way to compute the same magnitude.
Move negative inputs one step toward zero, take ordinary magnitude and
add the step back. This avoids the promotion of the smallest Int64 to
Float64. On Bool the step is false and both additions are OR. For
Float64 the proof checks that copying the sign of positive one clears
only the sign, even for a signaling NaN.

[PiScaling](PiScaling.lean) starts from the stored Float64 value of π.
It decodes the bits, forms the exact quotients π/180 and 180/π and checks
the nearest-even rounding of each against the stored conversion factor.
Both quotients lie strictly between the midpoints to the adjacent values.
Neither division is exact, so a runtime division can change floating-point
status even when it gives the expected bits. The model leaves decimal
parsing, compiler evaluation and hardware flags to separate checks.

[RoundingIdentities](RoundingIdentities.lean) checks ceiling by negating
before and after floor, and truncation by rounding the magnitude down and
restoring the sign. The reference algorithms inspect the exponent and
discarded fraction bits. They preserve both zeros and infinities. The
all-encoding result requires floor to quiet NaNs while retaining the sign
and lower 51 payload bits. The finite results need only the finite floor
contract. The expanded ceiling proof also uses the two unit subtraction
laws from ordinary negation. Real-number correctness, runtime agreement
and exception flags remain separate checks.

[SignLaw](SignLaw.lean) checks the one-argument `sign` and `*` formula for
all Int64 and Float64 bit patterns, both Booleans and lists of each type.
Subtract twice the negative bit from the nonzero bit. Both zeros give
positive zero and every NaN gives positive one. Int64 and Bool use that
integer stage directly. Float64 adds `0.0`. The model checks
conversion and addition only for the three possible results. It excludes
floating-point exception flags.
Examples distinguish this operation from `times` and `numpy.sign`.

[ReuseSign](ReuseSign.lean) checks NumPy recipes that reuse ordinary sign.
Int64 absolute multiplies the input by its sign with wrapping arithmetic,
including the smallest Int64. Int64 NumPy sign is ordinary sign. Float64
NumPy sign uses `numpy.isnan or numpy.logical_not` to gather from
`[sign y, y]` at rank zero, retaining both signed zeros and every NaN
encoding. The proofs reuse the existing sign, selection and absolute laws.
The earlier lookup recipes remain checked. Array laws assume elementwise
execution with preserved shape. Parser behavior, rank traversal and native
operations need separate checks.

[Selection](Selection.lean) checks two-entry lookups for `numpy.sign`
and `numpy.angle`. It compares the masked selection formulas with
ordered comparisons and branches on independently decoded IEEE fields.
For every binary64 encoding, both lookups retain NaN sign and payload.
Sign keeps negative zero, while angle maps it to the Float64 encoding
of π. A separate theorem covers signed 64-bit integers. These are
bit-level value proofs. They leave native floating-point flags,
array traversal, type promotion and parser behavior to other checks.

Run `lean FloatPredicates.lean` here. The three definitions use infinity,
NaN and sign tests. The specifications independently inspect the exponent
field or compare all 64 bits with the relevant infinity encoding. The
proofs cover every possible NaN payload and both zero signs. They assume
a bit-preserving cast and the usual Boolean and integer operations.

The same file checks all seven Float64 classifiers in the
[constructive SK trial](../primitive-basis/constructive/arrays.sk): `isinf`,
`isnan`, `signbit`, `isfinite`, `isposinf`, `isneginf` and `logical_not`.
Its `Constructive` namespace uses actual `List Bool.take`, `drop` and
right folds with the source's Boolean formulas. For every list of exactly
64 low-first bits, it proves that taking 52 fraction bits, dropping those
and taking 11 exponent bits, and reading the final sign agrees with the
native bitmask tests. A positional-value induction connects the folds to
zero and all-ones fields. A separate take/drop decomposition proves the
52/11/1 layout. Encoding the native word's digits back into a word is the
identity, so the final theorem covers every `BitVec 64`, including all
quiet and signaling NaN payloads, subnormals and both signs of zero.

The same construction proves four transformations for every encoding.
Absolute clears the sign bit, negative toggles it and the imaginary
part is positive zero. Sign keeps each zero or NaN unchanged, including
its sign and payload. Otherwise it builds one with the original sign.
A separate length theorem ensures each result has exactly 64 digits,
so decoding cannot hide an extra or missing bit.

`logical_not` matches the sign-cleared nonzero test in
[`numpy_truth.mojo`](../../../src/mojj/numpy_truth.mojo). Only bundled `Std`
is used; the printed axiom reports contain the standard logical axioms
`propext`, `Classical.choice` and `Quot.sound`, with no custom axioms,
compiled-check axioms or proof holes. Source-to-model correspondence is
manually inspected: the proof does not verify Scott encodings, unary width
construction, SK translation or fixed-point evaluation, Float64 bitcasts,
shape/dtype validation or traversal, or the Mojo compiler. The list theorems
require exactly 64 digits; malformed atoms and other dtypes are outside
their domain. They make no claim about floating-point exception flags.

The [recipe tests](../../test_recipes.mojo) exercise the parser, input
validation, array traversal and fused consumers outside this bit model.

## Log sigmoid and signed zero

[LogSigmoid](LogSigmoid.lean) models non-NaN binary64 inputs, including
infinities. For a finite correction with its sign bit clear, subtracting
it from negative zero gives its exact negation. Positive zero fails at
a correction of zero. The proof uses exact integer multiples of the
smallest subnormal and assumes rounding fixes representable magnitudes.

Both paths use the same exponential and logarithm. Given their range
contracts, `shared_result` proves both paths produce a value and
`bit_equivalence` checks its encoding. The list theorem assumes the
same traversal, shape and description. The [Mojo probe](../primitive-basis/predicate-status/log_expit.mojo)
checks examples with the platform math library, floating-point flags
and NaNs outside this model.

## Selecting items and flat indices

[NormalizeIndex](NormalizeIndex.lean) checks three ways to interpret
a signed index. Gather adds the extent to negative indices before the
bounds check. NumPy take in RAISE mode checks the interval first.
The [S/K construction](../primitive-basis/constructive/arrays.sk)
adds the raw 64-bit words and tests their sign bits. The rules agree
for all Int64 indices and nonnegative extents that fit Int64. Adding a
nonnegative extent to a negative index cannot overflow.

[Gather](Gather.lean) sequences those checks and concatenates contiguous
items. It proves the result length for the index shape followed by the
trailing source axes. Every index must be in bounds, even when the item
width is zero. After ravel, each item has one atom. The theorem
`flat_bits` then equates the block selection to reading individual
atoms by NumPy’s rule, including repeated positions, negative indices
and rejections. The atom type is arbitrary.

The models assume valid shapes, representable buffers and immutable
Int64 indices. They leave the evaluator, compiler, allocation failures,
native diagnostics and other control types to separate tests.

## Reversing all axes

[FlipAll](FlipAll.lean) proves that reflecting every row-major coordinate
and swapping opposite pairs in one flat buffer give the same source
index `n - 1 - i`. In [the phrase](../primitive-basis/flip-rank3.mojj)
the final reshape copies exactly `n` atoms into the saved shape. A scalar
keeps its only atom and an empty array keeps its dimensions without
reading any atoms. This covers arbitrary atom types and valid shapes.
The proof models the index permutation. Native validation, allocation
and the implementation of the swap loop require separate tests.

## Numbering and rotating a grid

[RotateBits](RotateBits.lean) reduces a signed 64-bit shift modulo a
positive extent. Read the magnitude from the high bit down. Doubling
the remainder and adding one bit needs at most one subtraction to
return to range. The sign correction agrees with the signed remainder
and adjustment in `_rotate`, even for the most negative word. The
wrapped coordinate stays in bounds and has an inverse.

[GridAxes](GridAxes.lean) connects ordered sums of per-axis contributions
to the last-axis-first division loop in `_iota` and `_rotate`. Each axis
can run forward, backward or from a cyclic shift. The two methods visit
the same offsets in the same order, and every position occurs once.
For signed iota the magnitude check rejects precisely a control list
containing Int64's minimum, even after a zero extent.

[AxisDigits](AxisDigits.lean) constructs the digits for a single signed
axis by folding over one slot per position. Start with the smaller of
the signed extent and −1. Each step appends the previous last value
plus one. Discard the seed and take absolute values. At position `i`
the result is `i` for a forward axis or `width - 1 - i` for a reversed
one. Width zero leaves no digits. Every intermediate integer fits
between the negative and positive of any bound covering the width and 1.

[RowCounter](RowCounter.lean) reaches the same digits from empty rows.
The final row starts the list. Each preceding row appends the length
of the list so far. The stored Int64 counts are exact through a list
of length 2⁶³. Shifting by `min(extent, −1) + 1` and taking the absolute
value gives the same ordered digits as `AxisDigits`. The proof assumes
the row layout. Its arithmetic bound can exceed the runtime limit on
the number of rows or the size of a result.

[SignedGridFold](SignedGridFold.lean) uses those digits to build a whole
grid. Each axis takes the number of offsets already built as its stride.
The proof shows that this count is the product of the trailing widths
and that every offset agrees in order with the native walk. An empty
list of axes gives one offset, zero. Any zero width gives no offsets.

[SignedGridBounds](SignedGridBounds.lean) checks the size guard for
the digit fold and its shortcut. Dividing the cell budget by each
positive width before multiplying accepts exactly the axes within
both limits. The guard scans from the front. The proof shows why this
also bounds each trailing grid built from the back, including every
digit, row base and sum. Excluding zero widths matters here. A shape
of `0 1000000` has no atoms, yet its last axis alone would require a
million digits.

These are models of the index calculations with valid controls and
representable sizes. The rotation proof starts after matching controls
to axes. Scalar extension, rank checks, allocation, reduction of the
[S/K definitions](../primitive-basis/constructive/arrays.sk) and
execution of compiled code are outside these theorems.

## Appending padded items

[JoinShape](JoinShape.lean) aligns ranks by prepending singleton axes.
A scalar instead supplies one whole item of the other side's shape.
Add the leading counts and take the larger extent along each remaining
axis. Pad each side to that common item shape and concatenate its atoms.

Why can each side use its own row count? The native loop decodes a
position relative to the start of that side, using the *combined* leading
extent. [JoinRegion](JoinRegion.lean) proves that the leading digit is
unchanged over the local range. For every trailing digit the padded take
and the native decoder either select the same input offset or both use
fill. Together the models prove equality of the two output lists and that
their length is the product of the result shape, including zero extents.

These theorems use natural sizes, total source functions, a common atom
type and the same fill. They leave storage validation, promotion, machine
overflow and the executable implementations outside the proof.

## Repeating items and changing axis order

[CopyItems.lean](CopyItems.lean) starts with valid source positions and
natural counts after scalar extension. Gathering repeated positions
emits exactly the atoms of a loop over items, repetitions and columns.
The output length is the sum of the counts times the item width.
[CopySites.lean](CopySites.lean) connects the
[point-free construction](../primitive-basis/copy-gather.mojj) to this
loop for one count per leading item. At each output site, sum the
indicators for inclusive prefix totals at or below that site. This gives
the source index, including when several zero counts tie. The theorem
`gather_eq_copy` composes the index result with the gather proof.

[CopyCapacity.lean](CopyCapacity.lean) shows that testing each signed
count against the remaining space, then testing the row count by division,
enforces the intended bounds on both the sites and the table. A prefix
fold adds contiguous segments of nonnegative counts, so every partial sum
fits as well. [CopyTable.lean](CopyTable.lean) reuses the signed column
fold from [InsertionTable.lean](../copy-search-proof/InsertionTable.lean).
It checks the row-major comparison offsets and connects the resulting
numeric indices to the direct copy loop. A singleton Boolean control gets
its numeric value at gather. The source and destination storage checks
remain separate.

[AxisOrder.lean](AxisOrder.lean) shows why a partial transpose can append
the requested axes after all unselected axes and check the final length.
For in-range axes the length equals the rank exactly when the request
has no duplicates. [PermuteAxes.lean](PermuteAxes.lean) shows that any
permutation of dense axes visits every source position exactly once.
[TransposeLoop.lean](TransposeLoop.lean) compares the Cartesian list of
offsets with the carry loop and its strided inner runs.
[AxisSelection.lean](AxisSelection.lean) adds signed index normalization
and proves agreement on rejection or the output shape and offset list,
including rank zero and empty axes.

[TransposeFold.lean](TransposeFold.lean) builds the addresses by adding one
axis at a time. For width `w`, digit `d` and old address `s`, the new
address is `d + w * s`. At every valid output coordinate, the fold gives
the row-major source address with the coordinates reversed. A bound on
the source size also bounds the intermediate arithmetic for each such
coordinate. With an empty axis there are no coordinates, so this bound
alone cannot rule out a large temporary grid.

These are list and natural-number models. They assume representable
buffers and arithmetic. They do not check allocation, compilation, or
the reduction budget of the S/K evaluator.

## Dropping items with signed take

Run `lean DropTake.lean` here. For each valid axis width and signed Int64
count, the [point-free phrase](../primitive-basis/drop-take.mojj) and
the native helper compute the same signed take. Shifting the count by
one width and testing for a change of sign keeps all intermediates in
Int64, including when the count is the smallest Int64. The resulting
interval has the clipped length and, when nonempty, the same first
source index.

[DropWidths](DropWidths.lean) derives the list of widths from the shape.
Decrementing before a zero-filled take and incrementing afterward gives
a scalar one unit of width per control. For arrays the first axes keep
their widths. The model checks empty controls, intermediate bounds and
agreement with the native helper across the entire list. It assumes
valid shapes, enough axes and a representable control tally. The parser,
control conversion, allocation and copying are outside this proof.

[StructuralBodies](StructuralBodies.lean) checks six leading-item definitions
on valid shapes with arbitrary atoms and fill. Binding signed one to
`drop` gives `behead` and `curtail`. A signed one-item take followed by
`gather` at scalar index zero gives `head` and `tail`. Scalars keep their
single atom. An empty leading axis yields a fill item, possibly with
zero atoms. Appending one to the shape before reading its head gives
`tally` even on a scalar. Prepending one to the shape and reshaping the
flat data gives the monad of `laminate`.

`contiguousHeadTail_gather_body` checks that copying a single block
produces the same array as the checked gather after take. The block
starts at zero for `head` and at the atom count minus the item width for
`tail`. `edgeBlock_bounds` proves both reads fit every nonempty payload.
With no atoms, the model fills one item of the requested width.

The two drop wrappers share a definition. Further theorems check retained
lengths and source bounds. The proof uses list operations on shapes,
`SliceRows` for signed coordinates, `Gather` for index validation and
block selection, and `FlipAll` for exact-size reshapes.
The model leaves parsing, control conversion, machine limits, storage
fields and native execution to separate checks.

[Difference](Difference.lean) pairs each row’s `behead` with its `curtail`.
For any binary operation, `ranked_eq_native` gives the same ordered pairs
as the flat loop for the last axis. Both reads stay within the row. A row
of width zero or one produces no pairs. `retry_exact` proves that checked
Int64 subtraction followed by a whole-array retry on overflow gives the
same values as wrapping every subtraction. This assumes valid Int64
inputs and representable indices. The model leaves empty-frame prototype
allocation, floating-point behavior and diagnostics to the Mojo tests.

[ReverseLeading](ReverseLeading.lean) models signed iota by reading
each row-major coordinate and reflecting it when its dimension is
negative. Negating only the tally selects every row in reverse order
while keeping each offset within its row. The proof checks gather bounds,
the exact reshape, agreement with a separate leading-row formula and
the result of reversing twice. It covers arbitrary atoms, scalars and
every zero-product shape. Native allocation limits and malformed input
handling are outside the model.

[StitchTable](StitchTable.lean) checks the shape and flat atom order of
monadic `stitch` for arbitrary valid arrays. It models the right fold in
`times insert` separately from the native shape product, which looks
for a zero first. Shape `[1, 0, 2^62, 2]` distinguishes them.
`guarded_eq_native` proves agreement of the shape calculations for
representable atom counts when empty arrays reuse the native check.

[DyadicStitch](DyadicStitch.lean) proves that appending each pair of
items and collecting the results in order gives the shape and atom
sequence of native two-argument stitch. It distinguishes a scalar
repeated across the frame from a vector of scalar cells. The model
assumes agreeing frames and one common atom type. It leaves promotion,
allocation and diagnostic order to the executable checks.

[DyadicLaminate](DyadicLaminate.lean) proves that the conditional
leading axis and reshape give the same items as the native scalar
and array branches. It reuses the append proof for both items.
Stacking a scalar with a 2-by-2 matrix shows why the scalar must
keep its shape until append extends it.

[RankFlip](RankFlip.lean) applies that same signed-iota definition to
each cell with one frame axis. For any shape with at least two axes,
`reverse rank _1` keeps the frame coordinate and all trailing offsets
while reflecting the second coordinate. Every zero-product shape stays
unchanged. The proof models cell extraction and assembly for a
shape-preserving verb. NumPy's axis check, storage and allocation
limits remain separate native obligations.

Three models check how a slice maps an output atom to a source atom
or to the dtype’s fill value.

* [SliceInterval](SliceInterval.lean) intersects the last axis with the
  readable part of the source. Copying that span into a filled row gives
  exactly the translated values, including disjoint and empty intervals.
* [SliceRows](SliceRows.lean) decodes each remaining coordinate by
  quotient and remainder. It proves the running stride and origin
  compute the same offset as translating each digit and flattening.
  Dropping never introduces fill on a valid output coordinate.
* [SliceCopy](SliceCopy.lean) starts the outer loop at the first covered
  column, as the native copier does. `span_eq` proves pointwise agreement
  with the coordinate rule at any rank with at least one axis.
  `span_fits` bounds the end of every copied span by the source length.

Axes in these models run from fastest varying to slowest varying.
Shape validation, scalar promotion, machine arithmetic in the copier,
mutable memory and allocation are outside the proof.

[SliceChoices](SliceChoices.lean) supplies another construction. Write
the source coordinates in order, pad the end with missing coordinates
and take the requested length. To take from the other end, reverse both
the input and the result. The same list rule covers truncation and
padding on either side.

[SliceOffsets](SliceOffsets.lean) combines the choices across axes in
row-major order. Each new digit replaces a partial offset `p` with
`width * p + digit`. A missing digit selects fill. The theorem
`select_eq_span` equates each atom of this selection to the modeled
span copy above. [RowMajor](RowMajor.lean) supplies the same flat range
decomposition used to verify the broadcast loop. These models start
from signed counts and leave the S/K encoding and reduction unverified.

## Boolean reductions and wrapping scans

Run `lean TruthReductions.lean` here. For any total test on the input
atoms, the early-exit definitions of any and all agree with negating
the opposite reduction on a negated lane, even when the lane is empty.
The same model proves that applying the test to a flattened lane and
inserting `and` gives the early-exit `all` result. Empty insertion gives
true. A singleton returns its test result, and longer lists fold from
the right, starting with the last bit. Negating this construction on
the negated lane gives `any`.

For `count_nonzero`, the same test produces bits. Inserting `plus` gives
integer zero for an empty lane and leaves a singleton as a bit. Adding
zero after insertion widens the singleton. The model proves the resulting
count and bounds every suffix count by the length of the input, so a lane
shorter than 2⁶³ atoms cannot overflow a signed Int64 accumulator.

Summing the double negation widens each Bool to Int64 and yields the
exact count when the lane has fewer than 2⁶³ atoms.

The same proof file relates a nonempty Int64 lane's final cumulative sum
to its whole sum modulo 2⁶⁴. This identity permits regrouping wrapping
additions. It says nothing about regrouping checked integers or Float64.
The [native tests](../../test_recipes.mojo) independently check dtype,
truth conversion, shape, signed axes and errors outside the lane model.

[SeededScans.lean](SeededScans.lean) models the four
[seeded integer phrases](../primitive-basis/scan-reductions.md).
Appending an identity makes the right fold defined even on an empty
lane. For addition and multiplication on 64-bit words, it agrees with
a left fold starting at the identity. Applying the same reduction to
each nonempty prefix yields the native scan in order, with exactly one
output per input. The proof covers widened Bool and arbitrary Int64
bits, including wraparound. It assumes a flat sequence of atoms and
leaves parser dispatch, storage and shape checks to the Mojo tests.

## Peak-to-peak range

[Range.lean](Range.lean) compares two separate extrema scans followed by
subtraction with the single pass in [the range kernel](../../../src/mojj/numpy_extrema.mojo).
Run `lean Range.lean` from this directory. The proof follows the same
ordered values in both scans until the first NaN or the end of the lane.
It covers scalars and every nonempty lane. A singleton maximum or minimum
returns the original atom, even if it is a signaling NaN.

Four assumptions connect the two paths. Subtracting a NaN from itself
must give its quieted bits, and subtracting that quieted NaN from itself
must preserve them. For non-NaNs, maximum with the negative infinity seed
and minimum with the positive infinity seed must preserve the input bits.
The proof checks the lane algorithm under those assumptions. It leaves
the concrete machine operations, selection of matching axes, empty-lane
errors, shape checks and dispatch to native tests.

The [native range replay](../../numpy/ptp/replay.mojo) checks the four
assumptions on 32,768 encodings. It samples eight fractions at each
sign and exponent, including six signaling NaNs and eight quiet NaNs
in total. It compares raw results from subtraction and LLVM's extrema
operations and checks the scalar range on each NaN. From the repository
root, run both compiler modes.

```sh
pixi run mojo run -I src tests/numpy/ptp/replay.mojo
pixi run mojo run --fp-mode contract=off -I src tests/numpy/ptp/replay.mojo
```

## Neighboring samples

[Panels.lean](Panels.lean) imports [Difference](Difference.lean). Run
`python3 check_models.py` to build the import first. The panel model
starts with the [two area phrases](../primitive-basis/sampled.md) on one
finite Float64 vector. It proves that pairing each sample with its
predecessor gives the same panel sequence as zipping behead and curtail,
then adding and halving. The total can pass that sequence to any shared
consumer, here the contiguous pairwise sum with positive zero for an
empty result. The running integral instead fuses each panel with the
next left-to-right addition. Its first result keeps the panel's own
sign of zero. This proof requires a nonempty input for the running
integral because the kernel rejects an empty one.

For the last-axis total, `row_totals_eq` compares the native reader's
two flat indices with the pairs from `rank 1` on extracted rows.
`row_bounds` keeps both samples inside their own row. `frame_length`
counts one result per row, even for an empty lane. The name retains the
native path on empty arrays, where rank could allocate a wide prototype.

Two arithmetic assumptions apply only to the sum of adjacent finite
inputs, which may itself overflow. Multiplication by one preserves the
rounded sum, and division by two agrees with multiplication by one half.
The model leaves these machine operations, the concrete pairwise tree,
array validation and compiler dispatch to the
[native checks](../../test_recipes.mojo).

## Whole-array mean and population variance

[PairwiseSum.lean](PairwiseSum.lean) models the [contiguous reduction](../../../src/mojj/_pairwise_sum.mojo)
as an explicit tree. Short runs start at negative zero. Runs of 8 through
128 atoms accumulate in eight lanes, combine adjacent pairs, then add
any tail. Longer runs split near the middle at a multiple of eight.
The whole sum adds positive zero at the root. Every read is in bounds.
Mapping a function over the input first gives exactly the same tree
as applying it at each read, even with unrelated out-of-bounds defaults.

[CenteredStatistics.lean](CenteredStatistics.lean) applies that result to
the [centered variance phrase](../primitive-basis/centered.md). For a
nonempty contiguous array, the mean divides the sum by the full atom
count. At zero degrees of freedom the native variance divisor is that
same count when it fits in a signed machine integer. If square agrees
with the separately rounded product of a deviation with itself, averaging
those squares agrees with the native second pass. The proof works with
nonassociative addition and keeps both signs of zero distinct.

These models assume the same input order and arithmetic operations.
They leave machine rounding, exception flags, validation and compiler
dispatch to executable tests. Scalar mean has a separate division-by-one
condition. The scalar variance fast path, empty inputs, axis selection
and other degrees of freedom are outside the variance theorem.

## Ordering binary64 encodings

[FloatOrder.lean](FloatOrder.lean) connects the
[constructive dyads](../primitive-basis/constructive/arrays.sk) to the
extrema model and the sign-mask specification for `copysign`. The ripple
comparator orders equal-sign magnitudes. Reversing that order for two
negative operands and checking signs first places negative zero before
positive zero. NaNs take a separate path that keeps the first NaN's
payload and sets its quiet bit. Sign transfer preserves all 63 low bits,
even for signaling NaNs.

`Constructive.dyads_correct` covers every ordered pair of 64-bit inputs.
Length proofs rule out losing or adding digits. The proof uses Boolean
lists and bit vectors. As for the classifier proofs, correspondence to
the SK program is manually reviewed. Array shapes, evaluation, and the
native floating-point operations remain outside the model.

[FloatStep.lean](FloatStep.lean) takes that ordering one step further.
For every pair of non-NaN encodings, `nextafter_bit_exact` proves that
the raw increment or decrement agrees with a separate sign-and-magnitude
specification. The result moves toward the target without passing it.
No representable value lies strictly between the source and the result.
Equal zeros take the target's sign. A step from zero takes the smallest
subnormal magnitude with that same sign. The proof includes infinities.
It excludes NaN handling, flags, the C library and the translation of SK
lists to bits. The model uses a ripple adder with one as its second
input and proves that this agrees with raw addition of one.

[FloatStepLists.lean](FloatStepLists.lean) connects that result to lists
of 64 bits in low-bit-first order. The increment recurrence flips the
first bit and recurs only on a carry. Complementing before and after it
gives decrement. The proof also relates the two signed comparisons in
`unequalBit` to bit inequality and checks the step's list branches.
The width result covers all inputs of that length. Numeric adjacency
and the result sign require two non-NaN inputs. Translating Scott lists
into Lean lists and evaluating the SK program remain outside the proof.

Run these files from this directory with the pinned Lean toolchain.
Keep the imported modules in a temporary search path.

```sh
(
  set -e
  work=$(mktemp -d)
  export LEAN_PATH="$work"
  for proof in CheckedAddition FloatPredicates Extrema; do
    lean -DwarningAsError=true -o "$work/$proof.olean" "$proof.lean"
  done
  lean -DwarningAsError=true -o "$work/FloatOrder.olean" FloatOrder.lean
  lean -DwarningAsError=true -o "$work/FloatStep.olean" FloatStep.lean
  lean -DwarningAsError=true FloatStepLists.lean
  for proof in CheckedAddition FloatPredicates Extrema FloatOrder FloatStep; do
    unlink "$work/$proof.olean"
  done
  rmdir "$work"
)
```

## Rounding finite binary64 values

[Rounding.lean](Rounding.lean) asks whether to add one to the integer
part of a magnitude. For every proper remainder and either sign it proves
truncation, floor, ceiling and nearest with ties to even. The nearest
answer minimizes exact scaled distance over all integers. The sign is
stored separately so rounding a small negative number can return −0.

[RoundingBits.lean](RoundingBits.lean) checks how
[the construction](../primitive-basis/constructive/arrays.sk) supplies
those decisions. Below one it compares the raw magnitude with one half,
including for subnormals. From one up to 2⁵² it splits off the fractional
bits. Their top bit weighs one half and the rest say whether any smaller
bit was set. The next retained bit determines parity. Clearing the low
bits and conditionally incrementing the rest gives the encoded answer,
including a carry into the exponent. At and above 2⁵² the shift saturates
and there are no bits to discard.

These are arithmetic and list models. They assume the indicated field
widths and split. The proofs do not evaluate the reducer, check bitcasts
or compare native floating-point flags. The native fixture checks cover
the separate implementation.

```sh
(
  set -e
  work=$(mktemp -d)
  export LEAN_PATH="$work"
  for proof in CheckedAddition FloatPredicates Extrema FloatOrder FloatStep FloatStepLists Rounding; do
    lean -DwarningAsError=true -o "$work/$proof.olean" "$proof.lean"
  done
  lean -DwarningAsError=true RoundingBits.lean
  for proof in CheckedAddition FloatPredicates Extrema FloatOrder FloatStep FloatStepLists Rounding; do
    unlink "$work/$proof.olean"
  done
  rmdir "$work"
)
```

## Eliminating named arguments

[Bracket.lean](Bracket.lean) proves the substitution rule behind the
[trial compiler](../primitive-basis/constructive/sk.py). For example,
applying the translation of `pick x y = x` to two terms reduces to the
first. In general, `compile_correct` allows any number of parameters,
any arguments of matching arity and any previous definitions that
preserve the two primitive names. It includes the shortcut that turns
`f x` into `f` when eliminating `x` and `f` does not mention it.

From this directory, run the Python binding tests and the comparison
with the pinned Lean toolchain.

```sh
python3 -B ../primitive-basis/constructive/test_sk.py
python3 -B check_bracket.py
```

[The checker](check_bracket.py) follows each definition in
[arrays.sk](../primitive-basis/constructive/arrays.sk) from its parsed
body to the graph returned by the Python compiler. Lean compares its
translation with the emitted tree. It then checks that substituting the
earlier definitions into that tree gives the linked graph. The checker
quotes each new application and refers back to earlier graph roots by
name to avoid expanding every shared subtree.

Finally, Lean applies `compile_correct` to each linked definition for
arbitrary arguments of matching arity. Substitution uses the environment
in scope at that definition. The theorem permits reduction anywhere in a
tree. It does not verify parsing, the Python code that quotes the graph,
sharing, lazy execution order, termination or the observation limit.

## From lambda terms to S and K

[Lambda.lean](Lambda.lean) starts with variables, application and nested
functions. For example, in `(λx. λy. x) a`, the result remembers where
to find `a`. Applying it later ignores the new argument. The call-by-name
rules store each argument with its caller’s environment. Looking up a
name uses the nearest binding, so an inner function can shadow a name
or refer back to an outer one.

The translation eliminates the innermost function first. It prefixes
source names so even variables called S and K cannot capture the two
combinators. Two theorems connect the languages.

- `only_sk` shows that a closed term translates to a tree with just S
  and K at the leaves.
- `from_source` shows that whenever the source evaluates to a function,
  the translated tree reduces to the translation of that function with
  its captured arguments substituted.

[LambdaPredicates.lean](LambdaPredicates.lean) makes the answer observable.
A Church numeral takes a step and a starting value, then applies the step
that many times. To test for zero, start at true and use a step that
ignores its argument and returns false. In lambda notation this is
`λn. n (λignored. false) true`. Here true and false select the first
and second argument respectively. The theorem `zero_sk` checks that
the translated program selects the correct answer for every natural
number, including zero.

More generally, `transfer` applies to any closed program that evaluates
on each Church numeral to `λyes. λno. yes` or `λyes. λno. no` with
those exact binder names. A matching S/K reduction exists and
[confluence](Confluence.lean) rules out a different bit on any other
successful read using the same two probes. The probes
come from the observer. Neither the program nor the numeral needs
them as primitives.

[LambdaNumerals](LambdaNumerals.lean) also lets a program return a
number. A Church input says how often to repeat an action. A Scott
output lets the reader ask whether the result is zero or has a
predecessor. For example, reading three exposes a successor three
times, then zero. Each predecessor can be a delayed computation that
still needs its original environment.

The theorem `church_to_scott_sk` checks this conversion for every
natural number and `successor_sk` checks the result `n + 1` on input
`n`. More generally, `LambdaNumerals.transfer` applies to a closed
program with a successful source reading on every Church input. The
exposed constructors use the binder names `zero` and `succ`, and the
translated tail must be free of both keys. The corresponding S/K
program has a successful reading and all successful readings agree.

[LambdaArithmetic](LambdaArithmetic.lean) takes two Church inputs. For
addition, start at `n` and apply the successor `m` times. For multiplication,
start at zero and repeat a block of `n` successors `m` times. Each block
captures `n` and takes the previous result as its argument. `transfer_binary`
lifts the two source evaluations to unique Scott readings of the closed S/K
graphs for every pair of natural numbers.

These are results about unrestricted trees. They establish forward
simulation of successful evaluation. They leave divergence, resource
limits and the Python reducer’s strategy open. The [executable trial](../primitive-basis/constructive/lambda_terms.py)
runs the three unary programs on inputs 0 through 64 and both binary
programs on all pairs from 0 through 8. For inputs 0 through 8,
[`check_bracket.py`](check_bracket.py) quotes the actual graphs before
evaluation and checks that Lean translates each program and numeral
to that same tree. The public Mojj parser has its own grammar.

[Observe](Observe.lean) runs those quoted trees with an argument stack.
Each application or S/K contraction spends one step. The checker allows
512 steps per head search and exactly enough constructors to include
the final zero. It checks 27 unary results and 32 binary results (all
pairs from 0 through 3) independently of Python. The
soundness theorem gives a reduction to each reported head with its
arguments still unevaluated. Every successful number agrees with any
declarative reading of the same tree. Failure can mean an exhausted
budget, an underapplied combinator or a malformed constructor. It
cannot establish divergence.

## What the compiled words compute

Compiling a definition faithfully leaves open whether the definition
itself is right. For example, changing the outer XOR in `sumBit` to AND
still gives a valid translation. It fails the equation for the sum bit
in [LinkedBits](LinkedBits.lean).

The same `check_bracket.py` run checks both properties. Each model states
the equations it uses in a `Laws` structure. The checker builds a lookup
table from word names to the actual roots of the linked graph. It applies
each word's substitution theorem at full arity to fill in those structures.
Lean checks that the resulting right sides match the model equations.
A shared word keeps the same root across models.

The following results hold for canonical inputs of the indicated kind.

* [LinkedLists](LinkedLists.lean) reduces the recursive fold on finite
  lists by induction. This gives append, map, reverse, length, ravel and
  itemize. [LinkedExtent](LinkedExtent.lean) converts a unary extent to its
  low 64 bits. [LinkedShape](LinkedShape.lean) uses it for shape and tally.
* [LinkedBits](LinkedBits.lean) derives the full adder from two-way
  selection. [LinkedAdder](LinkedAdder.lean) follows the carry through
  equal-length, low-bit-first lists. [LinkedSign](LinkedSign.lean) reads
  the last bit, and [LinkedScalar](LinkedScalar.lean) handles noun tags,
  ranks and scalar results.
* [LinkedArithmetic](LinkedArithmetic.lean) reduces checked Int64 addition
  and subtraction to the bit-vector model. [LinkedOrder](LinkedOrder.lean)
  gives the six signed comparisons and the two extrema.
* [LinkedSum](LinkedSum.lean) reduces a finite Int64 vector from the right.
  Every nonempty suffix sum must fit, even when the total fits. For example,
  `[-1, Int.MAX, 1]` fails on the last two items, while
  `[Int.MAX, 1, -1]` succeeds.
* [LinkedVector](LinkedVector.lean) checks the tag and rank test used by
  [LinkedTruth](LinkedTruth.lean) and [LinkedScan](LinkedScan.lean).
  On a Boolean vector, `numpyAny` and `numpyAll` give the disjunction and
  conjunction, including false and true respectively on empty input.
  On an Int64 vector, `numpySum` and every prefix returned by `numpyCumsum`
  keep the low 64 bits of the mathematical sum.

The graph check covers translation of every definition. The results above
cover only the named operations. They do not specify malformed inputs,
native error messages or the execution of Mojo code.

## Reading lazy results

Two evaluation paths can expose different expressions for the tail of a
list. Does a decoder have to read the same values from both? In the S/K
tree model the answer is yes, whenever both reads finish.

[Confluence](Confluence.lean) proves that any two finite reduction paths
from the same expression have a common continuation. A probe is a symbol
with no reduction rule. Once a result starts with a probe, further
reductions can only change its arguments. [Observations](Observations.lean)
projects a common continuation onto those arguments and repeats the
argument for each list item and each field of a noun.

[ObservedInt](ObservedInt.lean) reads the tag, scalar shape and 64 bits
in low-bit-first order. The empty result list means failure. The singleton
list containing a scalar means success. [ObservedVector](ObservedVector.lean)
also distinguishes a Boolean scalar and a vector with a specified length.
In particular, a singleton containing an empty vector is a successful scan.

[Compiled.lean.in](Compiled.lean.in) states the decoder conclusions against
the graph built by `check_bracket.py`. On canonical inputs, the indicated
result can be read and every successful read agrees with it. Try
`compiledSum` and `compiledWrapSum` to compare checked and wrapping sums.
For a direct noun result, `compiledRavel`, `compiledItemize`,
`compiledShape` and `compiledTally` determine the entire payload.
Shape and tally encode the low 64 bits of each extent. Itemizing
inserts a leading one without touching the atoms. As a result,
`compiledRavelItemizeSame` proves that raveling before or after
that insertion gives the same answer for every encoded payload,
including the tag and every bit of every atom.

The checker uses the pinned toolchain and the standalone model checker's
axiom allowlist for both the models and these conclusions.

These theorems do not say that any particular reduction strategy finishes.
They leave the Python decoder, graph sharing, operation budgets and
comparison against native Mojj to executable tests.

## Which gates suffice?

[GateBasis](GateBasis.lean) splits a truth table on the first input.
A NAND multiplexer selects the appropriate subcircuit. At a leaf, one
original wire suffices to make either constant. The constructor therefore
works at every positive arity. With zero wires there is no closed term.

[GateClassification](GateClassification.lean) reads the outputs for
`00, 01, 10, 11` as four binary digits. For each of the 16 gates the
kernel checks two masks of allowed tables, one for wires and one for
wires plus constants. Each mask contains the starting tables and is
closed under the gate. Induction covers circuits of any depth. A mask
that excludes `1110` rules out NAND. Explicit witnesses settle the
remaining cases. The [Python check](../primitive-basis/boolean.py)
computes the closures independently.

[GateUniversality](GateUniversality.lean) substitutes the witness at
every NAND and proves the resulting circuit realizes the original
function. Only NAND and NOR suffice with wires alone. Six gates suffice
individually with both constants. Strict less-than needs only true.
Without true it preserves false on all-zero inputs.

[ObservedGate](ObservedGate.lean) wires the synthesized circuit with
the compiled NAND word. The `compiledNand` theorem in
[Compiled.lean.in](Compiled.lean.in) checks existence and uniqueness
of the decoded bit against the linked graph. Neither the size of the
circuit nor a bound on execution time follows from this result.

To exercise the Python evaluator, run
`python3 -B tests/trials/lean-rewrite-checks/check_gates.py` from the root.
[GateSamples.lean.in](GateSamples.lean.in) exports the synthesized circuits
for all 276 truth tables of one, two or three inputs. The runner wires
each circuit with the linked `nand` word and decodes all 2,120 input rows.
This checks the evaluator and its sharing behavior on a finite sample.

## Seeded matrix products

[SeededMatmul.lean](SeededMatmul.lean) checks the [portable product
trial](../primitive-basis/matmul-seeded.md). Run
`lean -DwarningAsError=true SeededMatmul.lean` here.
`candidate_eq_native` compares shaped storage for arbitrary input sizes.
`candidate_cell_eq_tiled` checks that processing groups of 32 preserves
the multiply and add order at every output coordinate. These results
require no commutativity, associativity or identity law. They assume pure
operations with separate multiplication and addition. The model leaves
parser, compiler, memory effects and provider selection to separate checks.
