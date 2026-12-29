# Building array operations from S and K

Run `pixi run test-primitive-basis-constructive`. The same two reduction
rules compute NAND, shape, tally, ravel, axis-reversing transpose,
leading-item gather, flat NumPy take, reverse, head, tail,
signed multi-axis take and drop, behead, curtail, copy, partial axis transpose,
signed multidimensional iota, rotation, itemize, table, same-dtype append,
laminate and stitch,
checked Int64 increment, dyadic reshape, checked scalar Int64 addition,
subtraction, multiplication, negation, decrement, all six signed scalar comparisons, minimum, maximum,
right-to-left Int64 vector sum, wrapping NumPy Int64 vector
cumsum/sum/diff/cumprod/prod,
Bool vector diff/any/all/count_nonzero, and shape-preserving binary64
isinf/isnan/signbit/isfinite/isposinf/isneginf/logical_not and
absolute/negative/sign/imag/nan_to_num, finite binary64
trunc/floor/ceil/rint, plus equal-shape and broadcast binary64
minimum/maximum/copysign/heaviside/nextafter. Left insertion into a sorted
Int64 or Float64 vector accepts matching keys of any shape. Stable sort
and its index permutation accept vectors of all three dtypes. First
extremum indices use the flat storage order of any nonempty noun. The
[definitions](arrays.sk) include all
arithmetic, decisions, recursion, list operations and index generation.
This is a reference calculus for encoded Mojj nouns. The Mojj parser
doesn't accept these programs.

## What the two rules buy

Application associates left. With unrestricted term size and reduction,
the only built-in reductions are

```text
K x y   → x
S f g x → (f x) (g x)
```

To translate a lambda binding x, replace x itself by S K K, a term
independent of x by K applied to that term, and an application by S
applied to the translations of its two children. Applying each translation
to an argument substitutes that argument for x, by induction on the term.
The compiler can omit a wrapper when translating `x → f x` if `f` is
independent of `x`. Applying `f` directly to the argument gives exactly
the same application. This is eta contraction. For instance, `shape y = y shapeOf`
must keep its argument wiring, but `heads xs = map head xs` would reduce to `map head`.
Eliminating innermost bindings first therefore represents every closed
untyped lambda term. This gives the idealized model its universality.
The [nested lambda proof](../../lean-rewrite-checks/README.md#from-lambda-terms-to-s-and-k)
checks that each successful call-by-name evaluation has a corresponding
S/K reduction. It checks a zero test on every Church numeral.
[Returning a number](../../lean-rewrite-checks/LambdaNumerals.lean)
works too. The translated successor of `n` exposes `n + 1` successor
cells followed by zero, even when the reader has to compute the tail.
In particular, `fix f` expands to `f (fix f)` by self-application.
Lazy evaluation lets a fold on an empty list ignore the recursive call.

Try `python3 tests/trials/primitive-basis/constructive/lambda_terms.py`
from the repository root. In [that trial](lambda_terms.py), a string
names a variable, a pair applies the left term to the right one, and
`Lam("x", body)` binds `x`. The compiler gives variables a separate
namespace so even `Lam("K", "K")` means identity. The example checks
zero, conversion and successor on inputs 0 through 64.

[Addition and multiplication](../../lean-rewrite-checks/LambdaArithmetic.lean)
use only the same iterator and two result constructors. For example,
`3 × 2` repeats a pair of successor steps three times, starting at zero.
The trial checks both operations on all pairs from 0 through 8. Lean
proves the result for arbitrary natural numbers in the reduction model.

The [graph check](../../lean-rewrite-checks/check_bracket.py) compares a
sample of compiled trees with Lean before caching any reductions. A
[Lean observer](../../lean-rewrite-checks/Observe.lean)
also runs the quoted trees. It checks the selected branch and decodes
each number independently of the Python reducer on inputs 0 through 8
for unary programs and all pairs from 0 through 3 for binary programs.

The [compiler and reducer](sk.py) link each definition only to earlier
ones, starting with S and K. These two names are reserved even in
parameter lists so a binding cannot capture a combinator introduced
while translating another argument. The
[bracket abstraction proof](../../lean-rewrite-checks/README.md#eliminating-named-arguments)
checks translation and name resolution for every definition, then
applies the substitution theorem to the linked terms. The
[linked models](../../lean-rewrite-checks/README.md#what-the-compiled-words-compute)
also check what selected words compute on canonical inputs. For eleven
operations the [observation proofs](../../lean-rewrite-checks/README.md#reading-lazy-results)
show that every successful read in the S/K model agrees, even if different
reduction paths produce different unevaluated tails.
The [NAND proof](../../lean-rewrite-checks/README.md#which-gates-suffice)
also checks the bit selected by circuits for arbitrary truth tables with
at least one input, using the same compiled `nand` word at every gate.

A misspelled or recursively referenced name
fails at link time. When a saturated S or K application reduces, every
use of that node follows the cached result. The old application can
then release its arguments. This lets a long calculation discard earlier
states while keeping any subterms still in use. When several cached
results point to one another in a chain, the first link can go straight
to the end. The shortcut stops before applying the caller's arguments,
so a shared function still accepts different inputs.

The test runner normally limits each observation to one million evaluator steps.
The first constructor of a checked product has a separate limit below. Neither
the finite run nor the translation establishes universality of today's
Mojj phrase language.

## Where the information comes from

The [harness](check.py) encodes a noun as a function that supplies its
dtype, dimensions and row-major atoms to a consumer. Dtype tags 0, 1 and
2 denote Int, Float64 and Bool. Tags and extents are unary lists of true
bits. Each atom is a list of 64 bits (one for Bool), low bit first. A bit
selects one of two arguments. A list selects the empty case or passes its
head and tail to a handler. These constructors are themselves SK terms.
Float64 atoms encode their raw IEEE binary64 bits, including bit 63 for the
sign. The wire format prints that pattern as an unsigned UInt64 integer;
it is neither a numeric conversion to Int64 nor an absolute-value encoding.
Thus positive and negative zero, and both signs and payloads of NaNs,
remain distinct inputs.

The host serializes inputs and observes outputs using inert markers.
Every input must round-trip. No expected field, index vector, arithmetic
callback or native operation enters the evaluated program. Even the
64-bit integers returned by shape and tally are constructed in the
calculus. Tally uses one for scalars and the first extent otherwise.

## Transpose by extending prefixes

Start with offset zero. For each source extent d, enumerate digits j
from zero through d − 1. For each j, traverse the previous offsets p
and emit p × d + j. For shape (2, 3) the successive lists are

```text
[0]
[0, 1]
[0, 3, 1, 4, 2, 5]
```

The multiplication and addition append a digit to a row-major source
index. Putting the new digit in the outer loop makes the newest axis
the slowest varying one. Inductively the visited axes are in reverse
order after every step. A scalar keeps the single offset zero. A zero
extent empties the list and all later steps preserve emptiness. The
output shape is reversed independently, retaining empty dimensions.

## Selecting whole items

For a table of shape `2 3`, the two items are rows of three atoms.
Gathering with `1 0 1` copies the last row, then the first, then the
last again. The result has shape `3 3`. Ravel the table first and
the same indices select three individual atoms. This is how `numpyTake`
builds the default flat take from `gather`.

An item has as many atoms as the product of the trailing dimensions.
The result shape appends those dimensions to the index shape. A scalar
has one item of width one. Add the leading extent to a negative index
once, then require the result to lie in the axis. Even for a zero-width
item, a bad index rejects the whole selection. Success gives a singleton
list containing the noun. Failure gives an empty list.

`reverseItems` gathers the leading indices in descending order. For a
scalar the index is itself scalar. `headItem` and `tailItem` gather at
zero and minus one. On an empty leading axis they first supply one
item filled with the source dtype’s zero.

`numpyTake` requires Int64 indices. `gather` also accepts Boolean indices
as zero or one and empty Float64 indices. Nonempty Float64 controls
require the native tolerance rule and are outside this construction.

## Numbering and rotating a grid

For a two-by-three grid, the first axis contributes offsets `0 3` and
the second contributes `0 1 2`. Add each first-axis offset to all
the second-axis offsets in turn. Both operations below reuse this
construction at every rank.

* `iotaGrid` reverses the contributions for each negative extent.
  With `2 -3` the rows are `2 1 0` and `5 4 3`. An empty list of
  extents gives the scalar zero. A zero extent gives an empty array.
  Check every magnitude first because `Int.MIN` cannot be an extent.
* `rotate` shifts the contributions cyclically, then looks up the
  source atoms at the resulting offsets. A count of `1` for the
  second axis changes its list to `1 2 0`. Read each count one bit
  at a time, keeping the remainder below the extent. Even `Int.MIN`
  works without constructing a unary list of its magnitude.

Both accept scalar or vector Int64 and Bool controls. A nonscalar
source needs at most one shift per axis. Missing shifts are zero.
A scalar stays scalar with at most one shift, and gains one unit
axis per shift with two or more. Shapes and storage must fit, and
the unary calculations must be feasible. The [index proofs](../../lean-rewrite-checks/README.md#numbering-and-rotating-a-grid)
relate the contributions to the native division loop.

## Appending, laminating and stitching

Itemize adds a leading axis of length one. Table groups the same atoms
into one row per leading item and one column per atom in that item. A
scalar becomes a one-by-one table.

Append treats each missing outer axis as a singleton. A scalar supplies
a whole item by repetition. Add the leading counts and choose the larger
extent on each trailing axis. Now each input can use the same padded
offsets as signed take. Concatenate the two regions to finish the noun.
For example, appending a length-two vector to a three-column matrix
adds a row with a fill atom in its last column. The
[append model](../../lean-rewrite-checks/README.md#appending-padded-items)
checks the local offsets and the result size.

Laminate itemizes each nonscalar before appending. Keeping a scalar
unchanged lets it fill an entire item. Stitch applies append to pairs of
corresponding leading cells. A scalar repeats for every cell on the
other side. Two scalars just append. An empty frame still determines
the result shape even though there are no cells to visit.

These three dyads return a singleton on success and the empty list for
mixed dtypes or, for stitch, unequal nonscalar leading counts. Native
promotion of mixed dtypes is outside this construction.

## Copying items and choosing an axis order

Both constructions accept scalar or vector Int64 and Bool controls. They
return a singleton noun list on success and an empty list on rejection.
Float64 controls and higher-rank controls are outside this model. The
native verbs can lift over a frame of control vectors. Here the input
describes just one operation on a well-formed dense source.

For `copy`, write each leading index as many times as its count.
Counts `2 0 1` give positions `0 0 2`. These natural positions are already
in bounds, so `selectedItems` can gather whole blocks directly. A scalar
count repeats across the leading extent. A count vector must match that
extent, even for zero-width items. With a scalar source, every count
selects position zero. Counts must be nonnegative and the resulting
shape and storage must be representable. The [copy proof](../../lean-rewrite-checks/CopyItems.lean)
compares repeated positions with a loop over runs and atoms.

For `transposeAxes`, put the unselected axes first in source order, then
append the requested axes in the order given. For shape `2 3 4`, selecting
axis `1` gives order `0 2 1` and shape `2 4 3`. Normalize negative indices
before testing for duplicates. Once all axes are in range, a duplicate
makes the final order longer than the rank. Each source stride is the
product of the extents to its right. Enumerate contributions to the
source offset in the new order and add them, keeping the last output
axis fastest. Empty storage needs no addresses. The [axis selection proof](../../lean-rewrite-checks/AxisSelection.lean)
compares this construction with a traversal by strides.

The reducer limits the work for each observation. In a separate stress
case, reversing all six axes of shape `1 2 1 2 1 2` with `_1 _2 _3 _4 _5 _6`
exceeded the default million steps. It passed with five million steps.
The checked-in cases use the default limit.

## Taking and dropping along several axes

For a row of length three, taking five positions from the left gives
`0 1 2 · ·`. Each dot means fill with the dtype's zero. To take from
the right, reverse the coordinates, take five, then reverse the result.
That gives `· · 0 1 2`. Dropping one from the left keeps the last two.
The [coordinate proof](../../lean-rewrite-checks/SliceChoices.lean)
covers either sign, including requests longer than the axis.

Extend each existing flat position with every choice on the next axis.
Multiply by the width of that axis and add the chosen coordinate.
A missing coordinate makes the entire position a fill. This works for
any number of axes. The [offset proof](../../lean-rewrite-checks/SliceOffsets.lean)
connects these positions to a loop that copies contiguous row segments.

`takeItems` and `dropItems` accept an Int64 scalar or vector of counts.
Unspecified trailing axes keep their full width. A scalar source acquires
one singleton axis per count. Other sources reject excess counts.
Taking `Int.MIN` would require an unrepresentable extent and fails.
Dropping that many simply empties the axis. As for gather, all other
extents and storage must fit. `beheadItems` and `curtailItems` drop
one item from the left and right respectively.

## Reshape from an encoded shape vector

`reshape x y` accepts an encoded Int64 vector whose atoms are nonnegative
extents. It returns `[result]` on success or `[]` on a domain error. It
rejects negative extents and empty source data when the result would be
nonempty. Non-Int and non-vector left arguments are deliberately excluded
and also return `[]`. Native Mojj accepts some of these through its control
argument coercion and rank rules.

The program decodes the target from ordinary 64-bit atoms.
After checking sign bits, a right fold converts each low-bit-first integer
using `bit + 2 * remaining`. The result dimensions append the source's
trailing dimensions to those target extents, matching native Mojj's item
semantics. Their product starts at one. An empty target produces a scalar
for a vector source, while a zero extent makes the result empty. A scalar
source has no trailing dimensions.

A lazy fixed point repeats the source atom list. Taking the requested
number of atoms implements truncation and cycling without
converting payload bits. The zero-size branch avoids demanding that stream,
and the empty-source guard prevents a nonproductive cycle. All decisions,
bit decoding, multiplication, repetition and selection are SK definitions.

## Checked addition and a right fold

`add x y` accepts two Int64 scalar nouns. `sum y` accepts an Int64 vector
and returns an Int64 scalar. Both return `[result]` on success or `[]` on
overflow or an excluded dtype/rank. These domains are deliberately narrower
than native Mojj's numeric promotion, shape agreement and leading-item folds.

The full adder reads the low-bit-first atom lists together. At each bit,
the result is `a xor b xor carry` and the next carry is
`(a and b) or ((a xor b) and carry)`. All three operations are definitions
over bit selectors. The final carry is discarded to produce 64 result bits.
Signed overflow occurs exactly when the inputs have equal sign bits and
the result has the other sign. The input and result sign bits are selected
by a linear traversal of each bit list. No decoded integer enters addition.
The [Lean arithmetic model](../../lean-rewrite-checks/CheckedAddition.lean)
proves the ripple and overflow equations for every pair of Int64 inputs.
[LinkedArithmetic](../../lean-rewrite-checks/LinkedArithmetic.lean)
connects those equations to the compiled S/K words on encoded scalars.
The executable checks exercise the Python reducer and native Mojj.

`sum` right-folds that checked adder over the encoded atoms, with a successful
zero as its initial result. This gives zero for the empty vector. Adding
zero to the last atom also preserves native singleton behavior. An empty
result propagates through every earlier fold step. This preserves intermediate
overflow even when the unbounded mathematical total would fit. For example,
`[Int.MAX, 1, -1]` succeeds, while `[-1, Int.MAX, 1]` rejects because the
rightmost addition overflows. Mirrored negative examples check underflow.

## Subtraction from the same full adder

For two's-complement bit vectors, `x - y` has the same low 64 bits as
`x + (not y) + 1`. `subtractAtoms` therefore runs the existing `ripple`
with the second bit list complemented by `map not` and the initial carry
set to true. It rejects exactly when the original input signs differ and
the result sign differs from the left input. The final carry is discarded,
just as in addition. Every bit operation and the overflow decision reduce
to S and K. The evaluator and its step limit are unchanged.

The circuit never forms a checked negation of the right input. As a result, `Int.MIN - Int.MIN` returns
zero and `-1 - Int.MIN` returns `Int.MAX`, even though negating `Int.MIN`
alone must fail. `Int.MAX - (-1)` and `Int.MIN - 1` reject in the two
overflow directions. `negate y` is `subtract zero y`, and `decrement y`
is `subtract y one`, where the existing bit-list increment constructs one.
All three accept only Int64 scalar nouns and return `[result]` or `[]`.

## Wrapping NumPy vector scans and reductions

`numpyCumsum`, `numpySum`, `numpyCumprod` and `numpyProd` accept Int64
vectors. `numpyDiff` accepts Int64 or Bool vectors.
`numpyAny`, `numpyAll` and `numpyCountNonzero`
accept Bool vectors. Every word returns `[result]` on this domain or `[]`
for an excluded dtype/rank. These are restricted representations of the
corresponding public `numpy_*` operations, whose native domains also include
other dtypes, ranks and optional axes. The calculus supplies no axis or
`keepdims` argument.

Int64 arithmetic runs the same ripple adder as checked addition, discarding
the final carry without testing signed overflow. This produces the low 64
bits of every sum or difference. A left accumulator emits each prefix total
for `numpyCumsum`, preserving source order and returning an Int64 vector.
`numpySum` left-folds with zero and returns an Int64 scalar. Both therefore
wrap through `Int.MAX + 1` to `Int.MIN` and through `Int.MIN - 1` to
`Int.MAX`, while the existing checked `sum` still rejects overflowing
right-fold intermediates. The empty cumsum is an empty vector; the empty
sum is scalar zero.

`numpyCumprod` and `numpyProd` use shift/add multiplication with the same
wrapping adder and subtractor. A run of true multiplier bits from positions
`start` through `end` contributes `2^(end + 1) - 2^start`. Read the bits
from low to high, remembering the previous bit, initially false. Subtract
the current multiplicand on a false-to-true transition and add it on a
true-to-false transition. Equal adjacent bits leave the total unchanged.
Prepending a false bit doubles the multiplicand for the next position.
Each update consumes only the 64-bit total's width, so higher shifted bits
do not enter the result.

All 64 multiplier bits are visited. A run through bit 63 has an end term
of `2^64`, which is zero modulo `2^64` and needs no final update. This
handles signed two's-complement values directly: `-1` needs only the
initial subtraction, and `Int.MIN` subtracts the weight at bit 63.
`Int.MAX` needs two updates for its long run of ones. The new atom supplies
the multiplier's control bits, keeping the accumulated product lazy
between fold steps. No sign or magnitude traversal of an earlier product
is required before the next multiplication.

Nonempty inputs preserve the first atom directly. The common prefix
traversal emits every later accumulator for `numpyCumprod`; `numpyProd`
uses the existing left fold over the remaining atoms. Empty product one
is constructed by incrementing the bit-list zero. The empty cumulative
product is an empty Int64 vector, and the empty product is scalar one.
Overflow wraps at each step instead of rejecting.

`numpyDiff` walks adjacent atoms and emits right minus left for Int64,
using `right + complement(left) + 1` in the ripple adder.
Bool differences instead emit XOR of the adjacent bits and retain
the Bool tag. Empty and singleton inputs both produce empty vectors of the
original dtype. `numpyAny` folds OR from false, and `numpyAll` folds AND
from true, returning Bool scalars with the usual empty identities.
`numpyCountNonzero` conditionally increments a 64-bit zero for each true
atom and returns an Int64 scalar. Counts fit for native-sized input vectors.
All traversals, accumulators, choices and result dimensions are SK terms.

## Checking a signed product

`multiply` accepts two Int64 scalars. It reuses the wrapping product's
transition rule with a 128-bit total. Only the multiplicand needs sign
extension. Keeping the multiplier at 64 bits makes the missing final
transition do useful work. A negative multiplier ends with a run of ones,
so omitting its closing addition subtracts exactly `2^64` times the
multiplicand from the unsigned product. The result is the signed product.

`narrow` keeps the low 64 bits only when every high bit repeats the low
half's sign. Thus `2^31 * 2^32` overflows, while `-2^31 * 2^32` gives
`Int.MIN`. The [arithmetic proof](../../lean-rewrite-checks/CheckedProduct.lean)
shows that this round trip accepts exactly the products in signed range.
The connection to the list operations and the evaluator is tested.

Checking the high half forces the carry chain before the first constructor
can say whether there is a result. That one observation has a 24 million
step limit. In a local measurement the alternating multiplier
`0x5555555555555555` with multiplicand one needed about 13.8 million steps before
that decision. Later observations keep the ordinary limit. This is a
resource bound on these fixtures, without a termination guarantee.

The oracle applies `Times.dyad` to all 81 pairs of nine endpoint and
small values, four signed squares or products around the square-root
overflow boundary, four ordered power-of-two products and two alternating
multipliers. Of the 91 results, 52 fit and 39 overflow. Ten separate
checks cover excluded scalar dtypes and ranks on either side.

## Binary64 classification, transforms and dyads from fields

`numpyIsinf`, `numpyIsnan`, `numpySignbit`, `numpyIsfinite`,
`numpyIsposinf`, `numpyIsneginf` and `numpyLogicalNot` accept Float64 nouns
of any valid shape. Each returns `[Bool noun]`, preserving the original
dimensions, including scalar shape and every empty axis. Int and Bool
inputs return `[]`: the native words support other dtypes too, but
this extension deliberately studies binary64 fields.

`numpyAbsolute`, `numpyNegative`, `numpySign`, `numpyImag` and `numpyNanToNum` use the same
Float64 gate and dimension-preserving `mapFloat`, returning `[Float64 noun]`.
Their Int and Bool inputs also return `[]`. Absolute clears the sign bit;
negative toggles it. Both retain every fraction and exponent bit, including
NaN payloads. Sign returns each original signed zero or NaN unchanged and
signed one for every other value, including infinities. Imag returns
positive zero for every atom. NanToNum replaces NaNs with positive zero,
returns finite encodings unchanged and takes one raw step down from either
infinity. That clears the low exponent bit and sets all fraction bits, giving
the largest finite magnitude with the original sign.

`floatFraction` takes the first 52 low-order bits. `floatExponent` drops
those bits and takes the next 11. Their widths are constructed from unary
list arithmetic inside the calculus. Folding OR over the fraction detects
a nonzero payload; folding AND over the exponent detects an all-ones
exponent. Infinity has that exponent with a zero fraction; NaN has that
exponent with a nonzero fraction; finite values have any other exponent.
`sign` selects the last bit, retaining the sign of zero and NaNs.
Combining infinity with the sign or its negation distinguishes the two
infinities. Logical NOT requires both fraction and exponent to be zero,
ignoring the sign. It returns true for both signed zeros, and false for
every subnormal, normal, infinity and NaN.

`floatWithSign` joins the original fraction and exponent to a selected sign
bit. `floatSignedOne` constructs 52 false fraction bits, ten true exponent
bits, one false exponent bit, and the selected sign. `floatSign` selects the
original atom when `floatIsnan` or `floatLogicalNot` holds; otherwise it
selects that constructed signed one. Imag reuses the existing 64 false bits.

The step functions use the same equal-shape gate as the extrema below.
`numpyHeaviside` returns the second atom unchanged at either zero.
A negative input gives positive zero, a positive input gives one, and a
NaN gives the native word's fixed positive quiet NaN.

`numpyNextafter` takes one representable step from the first atom toward
the second. Equal inputs return the target, including the choice of sign
when both are zero. Leaving zero takes the target sign and the smallest
subnormal magnitude. Away from zero, stepping toward a greater value
increments a positive encoding and decrements a negative encoding.
Reversing direction exchanges those steps. Decrement complements every
bit, increments the result and complements again. The same rule moves
from either infinity toward a finite neighbor.

If either input is NaN the construction quiets the first NaN in argument
order. The native word calls the platform's `nextafter`. For this word
alone, comparisons identify all quiet NaNs regardless of sign and payload.
They retain every other bit, including the sign of an underflowed zero.
Floating-point exception flags are outside the model.

`numpyMinimum`, `numpyMaximum` and `numpyCopysign` accept two Float64 nouns
with exactly equal dimensions, returning `[Float64 noun]` with those dimensions.
This includes scalars and empty axes. Other dtypes or unequal shapes return
`[]`. Separate words handle trailing-axis broadcasting.
`listsEqual` compares both the dimension lists and their unary extents, and
`zipWith` pairs the atoms after that shape check.

The five `numpyBroadcast…` words share one rule. Read the shapes from the
right. Matching extents stay as they are. A singleton takes the other
extent, including zero. A missing axis counts as a singleton. Any other
pair rejects the whole shape. The result of `broadcastShape` is `[]` on
mismatch and `[shape]` on success, so the scalar result `[[]]` is distinct.

Read the output axes from the left to find the input positions. Start at
offset zero. For each axis, multiply the offset by the input extent and
add the coordinate, using zero on a singleton. For shapes `2 1` and `1 3`,
the output shape is `2 3`. The left positions are `0 0 0 1 1 1` and the
right positions are `0 1 2 0 1 2`. Gather the two streams and apply the
same atom rule as for equal shapes. An empty axis discards all preceding
offsets before the reducer needs to generate them.

[Broadcast](../../lean-rewrite-checks/Broadcast.lean) checks the logical
offsets and lifts the maximum identity to arrays. The
[trace proof](../../lean-rewrite-checks/BroadcastTrace.lean) relates
those visits to merged strided loops. These are mathematical models.
The reducer and native implementation are tested separately.

For non-NaNs, `floatLessBit` compares the raw representations using the
existing signed Int64 order. When signs differ it chooses the negative
operand. For two negative operands it reverses the raw-bit comparison.
This orders negative zero before positive zero, so minimum always selects
negative zero and maximum positive zero when the two zero signs differ,
in either operand order. Equal nonzero values already have identical bits.
When either input is NaN, both operations select the first NaN in
argument order. `floatQuietNan` sets fraction bit 51,
retaining the chosen NaN's sign and every other payload bit. This also
quiets signaling NaNs. Copysign reuses `floatWithSign` to retain the left
fraction and exponent and copy the right sign, preserving signaling payloads.

These are compositions of the existing list, Boolean and shape-preserving
noun constructors, compiled to closed S/K applications. Field extraction,
classification, transforms, ordering and result construction require no host bit
tests or floating-point arithmetic. The existing one-million-step observation
cap is unchanged. This does not add native Mojj phrase primitives or establish
a usable Float64 arithmetic basis.

## Four ways to round a finite Float64

Read `roundMagnitude` as one question. After dropping the fractional
bits, should we add one to the magnitude? Truncation never does.
Floor does for negative inputs with a fraction, ceiling for positive
ones. Nearest adds one above halfway, and at exactly halfway only if
the integer part is odd. All four preserve the input sign even on zero.

Below one the only answers are signed zero and signed one. For larger
values the exponent tells us how many fraction bits belong to the
integer part. The first discarded bit weighs one half. OR the lower
bits to distinguish a tie from a value just above it. For values from
one up to two the implicit one makes the integer part odd. From 2⁵² up
there are no fractional bits. The [arithmetic](../../lean-rewrite-checks/Rounding.lean)
and [bit decisions](../../lean-rewrite-checks/RoundingBits.lean) are
checked separately in Lean.

## Left insertion by counting

For each key, `leftIndex` counts how many rows come before it. Repeated
values therefore give the index of the first tie. The result has the
shape of the keys and Int64 atoms. The same order checks the rows in
pairs by zipping them with their tail. A descent rejects the entire
input, even when there are no keys. For binary64 we put all NaNs last
and tie the two signs of zero. The [insertion proof](../../copy-search-proof/README.md)
shows why this count agrees with binary search on ascending inputs.

Twelve fixtures compare against `numpy_searchsorted`. They include
singletons, empty rows and keys, scalar and rank-three keys, duplicates,
Int64 endpoints, adjacent integers above the exact Float64 range,
subnormals, infinities and both quiet and signaling NaNs. Nine domain
checks reject incompatible tags, non-vector rows and descending steps.

## Sorting keys and positions together

Pair each atom with its zero-based position. Fold from the right,
inserting the next pair before the first key that is greater than or
tied with it. When keys tie, the incoming pair came earlier in the
input and belongs first. Projecting the keys gives `numpySort`.
Projecting the positions as Int64 gives `numpyArgsort`. The two words
share `stableOrder`, down to the choice of comparison. It orders False
before True and reuses the insertion comparisons for Int64 and Float64.

The [Lean list proof](../../copy-search-proof/StableSort.lean) shows
why insertion preserves the original order within each tie. Sixteen
vector fixtures check both projections against the native words,
including duplicate integers above 2⁵³, both signs of zero, NaN payloads,
infinities, subnormals and empty vectors. Nine non-vector inputs per
word must produce the empty result list. The construction covers the
default vector axis. It does not implement general axis selection.

## Keeping the first winning position

`numpyArgmin` and `numpyArgmax` pair each atom with its flat position,
just as sorting does. Start with the first pair. Replace it only when
a later atom is strictly better. Return the winning position as an
Int64 scalar. Equal keys keep their earlier position, including the two
signs of zero. For a maximum, reverse the numeric comparison. Give NaNs
priority **after** choosing the direction, so the first NaN wins both
ways. The [list proof](../../copy-search-proof/FirstExtremum.lean)
explains why stopping there gives the same answer as scanning to the end.
[ExtremumBits.lean](../../copy-search-proof/ExtremumBits.lean) relates the
winning positions to the low-bit-first binary64 encoding.

Fourteen examples per operation check the native result and the S/K
result against explicit positions. They include scalars, matrices, a
rank-three array, repeated extreme integers, adjacent large integers,
both zero orders, subnormals, infinities, and quiet and signaling NaNs.
Six empty inputs per operation return the empty result list. Axis
selection, retained dimensions and native error messages are outside
this comparison.

## Signed binary text

`binaryRepr` maps an Int64 scalar to unpadded ASCII bytes. For a negative
input, subtract its bit pattern from zero and read the result as unsigned.
The magnitude of the most negative Int64 is then just the high bit.
Starting at that end, ignore zeros up to the first one. Reverse the
remaining low-bit-first list for printing, or supply one zero digit if
the list is empty. The two digit bytes differ only in their low bit.
Prepend the minus byte only for a negative input.

The [text model](../../lean-rewrite-checks/BinaryText.lean) proves that
every Int64 has the canonical signed spelling. The executable check
compares the bytes with both `binary_repr` and Python's signed binary
format for nine boundaries and both signs of powers 2² through 2⁶².
The other five examples exclude arrays and other atom types. This
construction produces encoded bytes. Converting them to a host string
is separate from the spelling.

## Finite remainders

For finite Float64 scalars and a nonzero divisor, `numpyFmod` computes
the remainder after truncating the quotient toward zero. Work on
magnitudes and keep the sign of the dividend, even if the result is zero.
If the dividend is smaller, return its original bits.

The calculation is long division in base two. At each step, subtract the
divisor if it fits and bring down the next bit. A normal divisor already
has a leading one, so the dividend's 53-bit significand needs at most
one subtraction to start. For a subnormal divisor, feed those 53 bits
one by one instead. Then bring down a zero for each unit of exponent
difference. Restore the leading one by shifting the remainder left and
lowering the exponent together. At the smallest exponent, a missing
leading one means a subnormal result.

The [Lean models](../../copy-search-proof/README.md#finite-floating-point-remainders)
prove the integer recurrence, working bounds, normalization and sign.
They also check the 55-bit subtract and restore step, the 11-bit
exponent counter and the final bit packing against those models.
[The raw-field proof](../../copy-search-proof/FmodFields.lean) connects
two finite input patterns to the packed result, with a nonzero divisor.
It includes the magnitude comparison and the subnormal prefix. The
translation from S/K to the model is manual.
The executable trial checks twelve pairs against the native Float64
bits and explicit expectations. Seven small cases run directly as well
as through the following observation protocol. Twelve excluded pairs
must return the empty list.

`remainderRuns` exposes the calculation as a lazy list of work states
followed by the answer. Each state holds 55 significand bits and an
11-bit counter. Reading them shares reductions without doing any part
of the arithmetic in Python. The final `remainderResult` selects the
last item with a left fold. The five longer tests use this protocol
to keep each observation within the step budget. In the longest case,
the largest finite magnitude divided by three minimum subnormal units
leaves two units after 2,100 work states, including normalization.

## Checks and limits

The [Mojo oracle](oracle.mojo) supplies 43 shapes per dtype. Those are
every shape of ranks zero through three with extents zero through two,
plus (2, 3), (2, 1, 3, 2) and (1, 2, 0, 3, 1). Each of 129 nouns gets
twelve native comparisons by dtype, shape and exact atom bits, including
negative zero and distinct NaN payloads. One compares two paths through
the library. Itemizing an array adds a leading axis of length one.
Raveling it removes that axis along with all the others, so the result
must agree with raveling the original input. The checker compares the
two S/K results and both native outputs. NAND gets all four input pairs.

Eight Int64, three Bool and four Float64 sources give 89 ordered pairs
within a dtype. All 89 append and laminate, 49 stitch and the other 40
reject stitch. Each of the three dyads also rejects a Bool/Int64 pair.

A separate grid crosses ten sources with ten index nouns. It includes
both Int64 limits, multidimensional indices, empty axes, and invalid
indices after valid ones. Gather accepts 50 of the 100 pairs and flat
take accepts 35. The oracle checks the other outcomes for rejection.
Three nonempty Float64 controls separately check the construction’s
domain boundary.

The same ten sources with eleven count nouns give 110 signed slice
pairs. Take accepts 77 and drop accepts 95. Both check all rejections.
Separate tests exclude higher-rank and non-Int64 counts and check that
dropping `Int.MAX` items leaves an empty vector.

Twenty scalar and vector controls crossed with the same ten sources
give 200 pairs for each of copy and partial transpose. Native copy
accepts 85 pairs and transpose accepts 108. Both comparisons include
rejections. Separate checks cover the excluded control ranks and types.

Thirteen controls on the ten sources give 130 rotation pairs, of
which 108 succeed. Signed iota checks 45 grids including two rejected
controls, `Int.MIN` alone and after a zero extent.

The increment program propagates a carry through low ones. It rejects
the whole noun if any atom has 63 low ones and a zero sign bit. Its
result is an empty list on error or a singleton list containing the
output noun. The native increment oracle is the monadic arm of
`GreaterEqual`. The 67 cases cover 2ᵏ − 1 for k from 0 through 63,
a signed matrix, a vector containing Int.MAX and an empty matrix.
Two cases must reject. Error text is outside the comparison.

The 75 native reshape comparisons cover ten target vectors against three
nonempty and three empty dtypes, then fifteen scalar and shaped-source
boundaries. The 29 rejected cases include negative extents (also Int.MIN),
negative extents following zero, and empty-to-nonempty results. Successful
cases include an empty target, zero axes in different positions, truncation,
cycling, trailing zero item axes, Int64 extrema, signed zero, distinct NaN
payloads and Bool atoms. Four additional checks reject left arguments outside
the trial domain. These exclusions have no native comparison.

All eight full-adder input triples check both result and carry bits. The
325 distinct native addition comparisons include every ordered pair from
`[Int.MIN, Int.MIN + 1, -2, -1, 0, 1, 2, Int.MAX - 1, Int.MAX]`, plus
both operand orders of `(2^k - 1) + 1` and `(-2^k) + (-1)` for k from
2 through 62. Alongside the boundary pairs, these exercise carry propagation
through every bit position. Twenty additions must reject. The native oracle
uses `Plus.dyad` and compares exact result bits and scalar shape.

The 102 distinct native sums cover the empty vector, each boundary singleton,
every ordered boundary pair, three ordinary multi-element vectors, three
pairs of cancellation witnesses with different intermediate-overflow behavior,
and two eight-element vectors that differ by one at the overflow boundary.
Twenty-four sums must reject. The oracle uses `Insert[Plus].monad`, Mojj's
right-to-left leading-item fold. The harness checks the identities of all
addition and sum fixtures, their counts and rejected counts. Ten additional
addition checks reject either argument with an excluded dtype/rank, and seven
sum checks reject excluded dtypes/ranks, including empty non-Int vectors and
an empty matrix. These seventeen exclusions have no native comparison.

The 325 distinct native subtraction comparisons include every ordered
boundary pair used for addition, plus `(2^k) - 1`, `0 - (2^k)`,
`(-2^k) - 1` and `-1 - (2^k - 1)` for k from 2 through 62. These cover
borrows across every bit position, equal operands, a right operand of
`Int.MIN`, and both signed overflow directions. Twenty cases reject.
Negation and decrement each get 131 distinct scalar comparisons covering the nine
boundary values and positive and negative powers of two for k from 2
through 62. Each rejects only `Int.MIN`. The oracle calls `Minus.dyad`,
`Minus.monad` and `LessEqual.monad`, respectively. The harness verifies
fixture identities, counts, rejections, scalar shapes and exact output bits.
Ten subtraction domain exclusions and five each for negation and decrement
check the same excluded dtypes/ranks as addition without a native comparison.

Signed scalar order reuses the ripple adder and the same Int64 scalar domain
checks. When operand signs differ, `lessBit` returns the left sign. When
signs agree, subtraction cannot overflow, so it returns the sign of
`x + complement(y) + 1`. The differing-sign branch never demands that
subtraction. Swapping the arguments gives `greater`. Negating each
strict comparison gives the opposite inclusive comparison. Two integers
differ exactly when one is smaller. Negating that test gives equality.
These rules rely on total integer order. They would misclassify NaNs.
`comparison` wraps any such bit as a Bool scalar noun.
`minimum` and `maximum` select the original atom bit lists. All eight return
`[result]`, or `[]` for excluded dtype/rank. The compiler eliminates their
binders to closed S/K applications, with no host comparison in the terms.

Each operation has 325 distinct native comparisons using exactly the
subtraction fixture pairs above, including both signed subtraction-overflow
directions and equality. Every in-domain pair succeeds, including all
twenty pairs where checked subtraction rejects. The six comparison oracles call the corresponding
Mojj predicates directly. The extrema oracles are Mojj's public `FloorMin.dyad` and
`CeilingMax.dyad`, the dyadic minimum and maximum verbs. Exact
dtype, scalar shape and atom bits are compared. The harness checks fixture
identities and uniqueness. Ten exclusions per operation reject either
argument with Bool/Float64 dtype or vector/matrix rank, including an empty
vector. These intentionally narrowed domains have no native comparison.

The NumPy extension compares 225 distinct Int64 vectors against each of
the public `numpy_cumsum`, `numpy_sum` and `numpy_diff` functions. Fixtures
include empty and boundary singleton vectors, all 81 ordered boundary
pairs, cancellation and prefix-order witnesses, two eight-element vectors,
and positive/negative carry chains for powers 2 through 62. Forward
differences exercise both subtraction directions, including extrema that
wrap. Another 67 distinct Bool vectors cover every bit pattern of lengths
zero through five, all-false/all-true longer vectors with counts 15 and 16,
and a nine-element alternating vector. Each gets native `numpy_diff`,
`numpy_any`, `numpy_all` and `numpy_count_nonzero` comparisons. A separate
23-vector set gets both `numpy_cumprod` and `numpy_prod` comparisons. These
bounded product fixtures include the empty identity, zero/one and signed
boundary singletons, mixed signs, zero absorption, both operand orders of
`Int.MIN * -1`, `Int.MAX * 2` and `3 * 2^62`, `Int.MIN * 2`,
`2^32 * 2^32`, `(2^32 - 1) * (2^32 + 1)`, and `Int.MAX * Int.MAX`.
The dense regression `[Int.MAX, Int.MAX, 2]` checks that the final product
decodes within the unchanged observation budget as well as the cumulative
prefixes.
All 989 comparisons require exact dtype, dimensions and atom bits, with fixture
identities and uniqueness checked. Ninety-four additional domain checks reject
excluded dtype/rank combinations, including scalars and empty matrices;
those deliberately narrowed exclusions have no native comparison.

The binary64 extension compares 288 distinct nouns against each of seven
public classifiers (`numpy_isinf`, `numpy_isnan`, `numpy_signbit`,
`numpy_isfinite`, `numpy_isposinf`, `numpy_isneginf`, `numpy_logical_not`)
and five transforms (`numpy_absolute`, `numpy_negative`, `numpy_sign`,
`numpy_imag`, `numpy_nan_to_num`) for 3,456 comparisons. Its 276 scalar fixtures take both
signs of 138 magnitude patterns. They include each fraction bit alone as
a subnormal, each exponent bit alone and omitted from an otherwise full
exponent, and each fraction bit alone under the all-ones exponent. The
remaining patterns include the largest subnormal, smallest normal's
successor, neighbors of one, 1.5, largest finite values, both infinities,
and quiet/signaling NaNs with distinct combined payloads. Both zeros and
the smallest normal are included in the bit sweeps. Twelve additional
shaped fixtures cover singleton vectors/matrices, a mixed sixteen-element
vector, ranks two through four, and empty axes in leading, middle and
trailing positions. The largest shaped fixture has sixteen atoms. Exact
Bool or Float64 dtype, dimensions and raw atom bits are compared; the harness
checks fixture identities and uniqueness. The transforms use all the same
scalar and shaped fixtures, including both zeros and the sampled NaN payloads.
Another 120 checks reject ten Int/Bool nouns across scalar, vector, matrix
and empty shapes. These deliberately excluded dtypes have no native comparison.

The four finite rounding rules each compare 145 nouns with the native
word. Both signs of 71 magnitudes place the half-unit at all 52 fraction
positions and probe signed zeros, subnormals, neighbors of ties, the
2⁵² boundary and the largest finite value. A vector, rank-three noun
and empty frame complete the 580 comparisons. Another 24 checks exclude
Int, Bool, infinities and nouns containing NaNs.

The five binary64 dyads compare 748 ordered noun pairs directly against
`numpy_minimum`, `numpy_maximum`, `numpy_copysign`, `numpy_heaviside` and
`numpy_nextafter` for 3,740 comparisons.
The 728 scalar pairs include the full ordered cross product of 22 signed
patterns including zeros, least subnormals, the subnormal/normal boundary, adjacent
normal values, largest finite values, infinities, two quiet NaN payloads
and a signaling NaN payload. Adjacent raw magnitudes at each bit boundary
from 1 through 62 add both signs and operand orders. Bit 52 is already in
the cross product. Twenty equal-shape cases reuse the twelve unary shapes,
with reversed raw atoms and both operand orders for nonempty shapes.
Raw-bit comparison checks quieting, payload and sign retention, both zero
tie orders, and empty results. Another 160 domain checks reject
Int/Bool operands in either position and unequal shapes, including equal
storage sizes, differing ranks, and empty axes with unequal extents.

The broadcast check compares 1,600 ordered shape pairs of rank zero through
three with extents zero through two. A separate 12 by 12 table checks the
five dyads against native outputs for compatible pairs and uses native
minimum to check rejection of incompatible pairs. Extra cases check dtype
rejection and empty shapes with a leading extent of 4,096 in both orders.

The [Lean model](../../lean-rewrite-checks/FloatOrder.lean) proves
minimum, maximum, copysign and their widths for every binary64 pair.
[FloatStep](../../lean-rewrite-checks/FloatStep.lean) proves immediate
numeric adjacency for the step model on all non-NaN pairs. It models
`inc` with a ripple adder and proves agreement with raw addition of one.
[FloatStepLists](../../lean-rewrite-checks/FloatStepLists.lean) connects
the low-bit carry recurrence, complement-based decrement and two signed
comparisons in `unequalBit` to this result for lists of 64 bits. See
[the proof guide](../../lean-rewrite-checks/README.md#ordering-binary64-encodings)
for the reproduction commands and the boundary between the bit model
and the evaluator.

This is a sufficient basis for these encoded computations. It leaves
minimum cardinality, the cost of a practical native array basis, other
public operations, parser limits, differentiation and descriptions open.
Unary extents and list indexing make large shapes expensive. Reshape's
finite fixtures use extents at most four. The trial leaves native
Int64 shape-product and storage-byte overflow checks open. Claims of native
agreement require products within native limits and reductions within the
observation budget. Malformed encodings are outside the domain. No timing
or resource equivalence is claimed. Addition and sum support the full signed
Int64 atom range, as do subtraction, negation, decrement and all eight signed
order operations and the wrapping NumPy Int64 words. The finite fixtures do
not exhaust it. Product fixtures have at most four elements and stay
separate from the larger sum/difference sweep because bitwise multiplication
costs more evaluator steps. Only the first observation of a checked scalar product
uses the larger budget described above. Other Int64 vector fixtures have at most eight elements and Bool
fixtures at most sixteen. General array arithmetic, Float64 addition and
multiplication, Bool arithmetic beyond differences and truth reductions, higher-rank
scans/reductions/differences, explicit axes, `keepdims` and diagnostic text
remain outside this extension.
The elementwise binary64 definitions accept arbitrary well-formed bit
patterns and shapes (compatible shapes for broadcast dyads), subject to the same native
shape limits and observation budget. The finite fixtures do not exhaust
either domain.
The [inline substitution study](../../../../docs/PRIMITIVE-BASIS.md#how-much-can-fixed-inline-substitution-remove)
asks a separate question about replacing a verb inside existing phrases.
