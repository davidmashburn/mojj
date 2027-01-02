# From primitives to phrases

Start with a question about a list of numbers. What is their mean?
Here are the definitions as you would read them for one input.

<pre data-mojj="mojj"><code><strong>sum</strong> <em>is</em> <strong>plus</strong> <ins>insert</ins>
<strong>mean</strong> <em>is</em> <strong>sum</strong> <strong>divide</strong> <strong>#</strong></code></pre>

Read the second line as “sum divided by tally.” With one input, `#`
means `tally`. With two it [has a different job](CLI.md#read-a-named-verb).
Both `sum` and `tally` receive the same input. For `2 4 9`, the sum is
15, the tally is 3, and the mean is 5.
There are no variables to thread through the two calculations.

## Where does the count come from?

<pre data-mojj="mojj"><code><strong>head</strong> <em>is</em> (<em>0</em> <ins>bind</ins> <strong>gather</strong>) <ins>of</ins> (<em>1</em> <ins>bind</ins> <strong>take</strong>)
<strong>tally</strong> <em>is</em> <strong>head</strong> <ins>of</ins> (<strong>append</strong> <ins>bind</ins> <em>1</em>) <ins>of</ins> <strong>shape</strong></code></pre>

Read `of` from right to left. `bind` fixes one argument on the side
where you see it. So `tally` gets the shape, appends a one, then reads
the first item.

| Input | Shape | After appending 1 | Tally |
| --- | --- | --- | --- |
| Scalar | `[]` | `[1]` | 1 |
| Three numbers | `[3]` | `[3, 1]` | 3 |
| Two rows of three | `[2, 3]` | `[2, 3, 1]` | 2 |
| No rows of three | `[0, 3]` | `[0, 3, 1]` | 0 |

Why take one item before gathering it? `head` must also work on its
own. Taking one item from an empty matrix supplies a row of fill values.
Gathering position zero then returns that row. The appended one in
`tally` already guarantees a nonempty list of dimensions.

## How do we average every atom?

For a matrix, ordinary `mean` averages the leading items, giving one
answer per column. Ravel first and the tally counts every atom. The
[whole-array definitions](../tests/trials/primitive-basis/centered.md)
use that count and the pairwise grouping of `numpy.sum`.

<pre data-mojj="mojj"><code><em>atomCount</em> <em>is</em> <strong>tally</strong> <ins>of</ins> <strong>ravel</strong>
<em>wholeMean</em> <em>is</em> <strong>numpy.sum</strong> <strong>divide</strong> <em>atomCount</em>
<em>deviations</em> <em>is</em> <strong>right</strong> <strong>minus</strong> <em>wholeMean</em>
<em>populationVariance</em> <em>is</em> <em>wholeMean</em> <ins>of</ins> <strong>square</strong> <ins>of</ins> <em>deviations</em>
<em>populationStd</em> <em>is</em> <strong>numpy.sqrt</strong> <ins>of</ins> <em>populationVariance</em></code></pre>

For the rows `1.0 2.0 3.0` and `3.0 4.0 5.0`, the six numbers sum to
18. Their mean is 3. The deviations are `_2 _1 0` and `0 1 2`, so their
squares sum to 10. Divide by 6 to get the population variance.

These steps explain `numpy.mean`, `numpy.var` and `numpy.std` for
nonempty finite Float64 inputs. The mean definition also works for
infinities and NaNs. Variance keeps its native rules for those inputs.
Both use native reductions for empty arrays and selected axes.

## What do the definitions use?

The [executable reference table](../tests/trials/primitive-basis/phrase-ledger/outputs/reference-bodies.md)
contains 86 definitions, 65 for one argument and 21 for two. Expand each
name until no further definition applies and count each distinct dependency
once for calls without a selected axis. The **32 leaves** comprise
**19 operations, 4 modifier forms and 9 typed literals**.
This count covers the written phrases. The evaluator still checks inputs,
pairs broadcast atoms and handles cases such as integer overflow.

The [reading order](../tests/trials/primitive-basis/phrase-ledger/outputs/reference-bodies.md#reading-order)
groups the definitions by the earlier words they need. For example,
`head` uses the basis directly, `tally` uses `head`, and `reverse` uses
both `tally` and `behead`.

The parser also expands familiar shorthand such as `sum` and `mean` before
evaluation. Those two spellings add nothing to the 86.

| Family | Operations left after expansion |
| --- | --- |
| Arithmetic and order | `minus`, `times`, `divide`, `less`, `min` with two arguments |
| Array structure | `shape` and `ravel` with one argument, and `reshape`, `append`, `take`, `gather` with two |
| Numerical operations in the NumPy vocabulary | `copysign`, `floor`, `sqrt`, `cbrt`, `exp`, `log1p`, `i0` |
| NumPy reduction | `sum` |

The four modifier forms are reduction (`insert`), pairing every item on
the left with every item on the right (`table`), and applying a word at
a chosen cell rank (`rank` with one or two arguments). The literals
include the bits, minus one, floating-point constants and a two-entry
lookup table for angles. For example, `1` and `1.0` count separately because they
have different types. The [counting rules](PRIMITIVE-BASIS-COUNTING.md)
let us connect inputs and outputs freely with projections, composition,
binding, argument reuse or exchange, and trains such as `sum divide tally`.

## Could we start with just π?

Yes, for the values in this table. Start with the Float64 approximation
of π. Subtract it from itself to make floating-point zero. Divide it by
itself to make floating-point one. Two comparisons give the bits.

<pre data-mojj="mojj"><code><em>circleRatio</em> <em>is</em> <em>3.141592653589793</em>
<em>zeroFloat</em> <em>is</em> <em>circleRatio</em> <strong>minus</strong> <em>circleRatio</em>
<em>oneFloat</em> <em>is</em> <em>circleRatio</em> <strong>divide</strong> <em>circleRatio</em>
<em>zeroBit</em> <em>is</em> <em>circleRatio</em> <strong>less</strong> <em>circleRatio</em>
<em>oneBit</em> <em>is</em> <em>zeroFloat</em> <strong>less</strong> <em>circleRatio</em></code></pre>

Subtract the true bit from the false bit to get the integer −1. Reshape
π into an empty vector and take its minimum to get positive infinity.
Append π to floating-point zero for the angle table. Build 180 as
5 × 6² and divide π by 180 and 180 by π for the conversion factors.

The [complete trial](../tests/trials/primitive-basis/one-constant.mojj)
constructs all nine literals. Expanding those nouns leaves **24 distinct
dependencies** in the [same 86 definitions](../tests/trials/primitive-basis/phrase-ledger/outputs/reference-bodies.md#constructing-the-literals).
That counts 19 operations, four modifier forms and one constant.
[Lean](../tests/trials/lean-rewrite-checks/PiScaling.lean) checks the
two quotients under nearest-even rounding. The evaluator keeps the stored
factors because [runtime division](../tests/trials/primitive-basis/predicate-status/scales.mojo)
can raise the inexact flag even when every bit of the result agrees.

## How do we count without a counting primitive?

For a nonnegative scalar we can even count without addition.
[Start with empty rows](../tests/trials/primitive-basis/empty-rows.md).
The last row is an empty list. For each preceding row, append the shape
of the current list. Its shape is its length as a one-element vector.
After three steps we have `0 1 2`. The only dependencies are `shape`,
`reshape`, `append` and `insert`.

The named `iota` definition also handles reversed axes.
For an axis of length three we need three steps. Reshape zero to get
three slots. The value in each slot is irrelevant. Each step appends
one more than the last number we have.

<pre data-mojj="mojj"><code><em>grow</em> <em>is</em> <strong>right</strong> <strong>append</strong> (<strong>increment</strong> <ins>of</ins> <strong>tail</strong> <ins>of</ins> <strong>right</strong>)
<em>slots</em> <em>is</em> (<strong>reshape</strong> <ins>bind</ins> <em>0</em>) <ins>of</ins> <strong>numpy.absolute</strong>
<em>digits</em> <em>is</em> <strong>numpy.absolute</strong> <ins>of</ins> <strong>behead</strong> <ins>of</ins> (<em>grow</em> <ins>insert</ins>) <ins>of</ins> (<em>slots</em> <strong>append</strong> (<strong>min</strong> <ins>bind</ins> <em>_1</em>))</code></pre>

The starting number is the smaller of the signed extent and −1.
Discard it after the fold, then take absolute values.

| Extent | Seed | After all steps | Digits |
| --- | ---: | --- | --- |
| 3 | −1 | −1, 0, 1, 2 | 0, 1, 2 |
| −3 | −3 | −3, −2, −1, 0 | 2, 1, 0 |
| 0 | −1 | −1 | empty |

For several axes, build the last axis first. If the trailing grid
contains three positions, the next axis starts a new row every three
positions. Multiply its digits by three and add the trailing offsets
to each. For `2 _3`, the two rows are `2 1 0` and `5 4 3`.

<pre data-mojj="mojj"><code><em>extendGrid</em> <em>is</em> <strong>ravel</strong> <ins>of</ins> (((<em>digits</em> <ins>of</ins> <strong>left</strong>) <strong>times</strong> (<strong>tally</strong> <ins>of</ins> <strong>right</strong>)) (<strong>plus</strong> <ins>table</ins>) <strong>right</strong>)
<em>offsets</em> <em>is</em> (<em>extendGrid</em> <ins>insert</ins>) <ins>of</ins> (<strong>append</strong> <ins>bind</ins> <em>0</em>) <ins>of</ins> <strong>ravel</strong>
<em>enumerateGrid</em> <em>is</em> (<strong>numpy.absolute</strong> <ins>of</ins> <strong>ravel</strong>) <strong>reshape</strong> <em>offsets</em></code></pre>

The [runnable definition](../tests/trials/primitive-basis/iota-digits.mojj)
starts with signed integer controls. [Lean](../tests/trials/lean-rewrite-checks/AxisDigits.lean)
checks the digit rule for any width. The
[whole-grid proof](../tests/trials/lean-rewrite-checks/SignedGridFold.lean)
shows that the fold produces the same offsets in the same order as
the native walk for any number of axes. It models unbounded integers.

Repeated append copies a growing list,
so even in reference mode `iota` uses its native loop for widths above 256
or more than 4,096 output atoms. Framed controls and zero widths also use
the native path. A zero width can hide an enormous trailing grid.
A [separate proof](../tests/trials/lean-rewrite-checks/SignedGridBounds.lean)
checks that the size limits bound the intermediate digits and offsets.
They cannot guarantee that enough memory is available.

## How do we transpose any number of axes?

Build a grid of addresses, then read the flattened input at those addresses.

<pre data-mojj="mojj"><code><em>addAxis</em> <em>is</em> (<strong>iota</strong> <ins>of</ins> <strong>left</strong>) (<strong>plus</strong> <ins>table</ins>) <strong>times</strong>
<em>widths</em> <em>is</em> (<strong>append</strong> <ins>bind</ins> <em>0</em>) <ins>of</ins> <strong>reverse</strong> <ins>of</ins> <strong>shape</strong>
<em>addresses</em> <em>is</em> (<em>addAxis</em> <ins>insert</ins>) <ins>of</ins> <em>widths</em>
<em>swapAxes</em> <em>is</em> <em>addresses</em> <strong>gather</strong> <strong>ravel</strong></code></pre>

For two rows of three, `widths` gives `3 2 0`. The last zero is the
starting address. Read the fold from the right. First, `2 addAxis 0`
gives `0 1`. Next, `3 addAxis 0 1` multiplies those addresses by three
to get `0 3`. The table adds each digit from `iota 3` to both addresses.

| Digit | First column | Second column |
| --- | --- | --- |
| 0 | 0 | 3 |
| 1 | 1 | 4 |
| 2 | 2 | 5 |

The grid already has the transposed shape. Each additional axis repeats
the same step, multiplying by its width and adding a digit. The
[Lean proof](../tests/trials/lean-rewrite-checks/TransposeFold.lean)
checks the address calculation. The [runnable phrase](../tests/trials/primitive-basis/transpose-fold.mojj)
also covers empty arrays. The named word handles empty arrays directly
because a zero width can appear after a very large intermediate grid.

## How can subtraction give us addition?

<pre data-mojj="mojj"><code><em>reflect</em> <em>is</em> <em>_1</em> <ins>bind</ins> <strong>minus</strong>
<em>addInts</em> <em>is</em> <em>reflect</em> <ins>of</ins> ((<em>reflect</em> <ins>of</ins> <strong>left</strong>) <strong>minus</strong> <strong>right</strong>)
<em>addFloats</em> <em>is</em> <strong>left</strong> <strong>minus</strong> (<strong>negate</strong> <ins>of</ins> <strong>right</strong>)</code></pre>

To add 7 and 4, reflect 7 to get −8, subtract 4 to get −12, then
reflect again to get 11. Why reflect around the gap between −1 and 0?
Negating the smallest Int64 would overflow. Subtracting it from −1
gives the largest Int64, and vice versa. [Lean checks](../tests/trials/lean-rewrite-checks/ComplementAddition.lean)
that the middle subtraction overflows exactly when the sum does.

If either atom is floating point, promote both to Float64 first.
For finite pairs we can now subtract the opposite of the right atom.
Nonfinite pairs use native addition to preserve NaN bits and exception
flags. The [trial](../tests/trials/primitive-basis/checked-addition.mojj)
compares the two formulas with `plus`, which uses native addition by default.

For a Float64 vector containing a NaN, both evaluators run the same
native right fold for `sum`. When two NaNs meet, swapping the operands
can change which payload survives. Even with the same scalar addition,
the compiler can choose different operand orders in two separate loops.

## Can minimum also give us maximum?

Use the same reflection as in addition. For 7 and 4 the reflected
values are −8 and −5. Their minimum is −8. Reflect again to recover 7.

<pre data-mojj="mojj"><code><em>reflect</em> <em>is</em> <em>_1</em> <ins>bind</ins> <strong>minus</strong>
<em>maxInts</em> <em>is</em> <em>reflect</em> <ins>of</ins> ((<em>reflect</em> <ins>of</ins> <strong>left</strong>) <strong>min</strong> (<em>reflect</em> <ins>of</ins> <strong>right</strong>))
<em>maxFloats</em> <em>is</em> <strong>negate</strong> <ins>of</ins> ((<strong>negate</strong> <ins>of</ins> <strong>left</strong>) <strong>min</strong> (<strong>negate</strong> <ins>of</ins> <strong>right</strong>))</code></pre>

For two bits, maximum is simply `or`. For mixed pairs, promote both
atoms before reversing the order. Ordinary `min` and `max` both choose
the right input on a tie or when either input is a NaN. That explains
why [the float formula](../tests/trials/primitive-basis/strict-maximum.mojj)
gives negative zero for `0.0 max _0.0`. [Lean checks the scalar rules](../tests/trials/lean-rewrite-checks/StrictMaximum.lean)
after promotion, including the exact bits of a selected NaN.

## What else can we build?

A fixed argument can itself be a calculation. For example,
`halve` is `divide bind (1 plus 1)`. Both ones and the addition
are already available, so we need no extra constant for one half.

Trapezoidal integration builds on that average. At unit spacing, each
interval contributes the average of its two samples. Apply the same
[three steps](../tests/trials/primitive-basis/sampled.md) to each row.

<pre data-mojj="mojj"><code><em>panels</em> <em>is</em> <strong>halve</strong> <ins>of</ins> (<strong>behead</strong> <strong>plus</strong> <strong>curtail</strong>)
<em>totalArea</em> <em>is</em> <strong>numpy.sum</strong> <ins>of</ins> <em>panels</em>
<em>rowArea</em> <em>is</em> <em>totalArea</em> <ins>rank</ins> <em>1</em></code></pre>

The choice of `numpy.sum` fixes how panel areas are grouped. A different
grouping can change the answer when large terms cancel.

`drop` uses `take` from the opposite end. Drop two items
from the front of a five-item list and the last three remain. Drop two
from the back and the first three remain. The [signed-count definition](../tests/trials/primitive-basis/drop-take.mojj)
works independently along each selected axis. That also gives us
`behead` (`1 bind drop`) and `curtail` (`_1 bind drop`).

Use both ends to find [adjacent differences](../tests/trials/primitive-basis/scan-reductions.md).
For `1 4 9`, `behead` gives `4 9` and `curtail` gives `1 4`.
Subtract the two lists to get `3 5`.

<pre data-mojj="mojj"><code><em>differences</em> <em>is</em> (<strong>behead</strong> <strong>minus</strong> <strong>curtail</strong>) <ins>rank</ins> <em>1</em>
<em>changes</em> <em>is</em> (<strong>behead</strong> <strong>unequal</strong> <strong>curtail</strong>) <ins>rank</ins> <em>1</em></code></pre>

`rank 1` repeats the calculation for each row. By default, `numpy.diff`
uses the second phrase on Boolean inputs. For integers it wraps on
overflow, where the first phrase by itself raises an error.

To pick individual atoms from anywhere in an array, `numpy.take`
uses `right gather (ravel of left)`. Flatten the left array and
use the integers on the right as positions. The positions determine
the shape of the answer.

What if the smallest value occurs twice, once as `-0.0` and once as
`+0.0`? Ordinary `min` takes the right value on a tie. To make negative
zero win in either order, [take two minima](../tests/trials/primitive-basis/signed-minimum.mojj).

<pre data-mojj="mojj"><code><em>least</em> <em>is</em> <strong>min</strong> <ins>insert</ins>
<em>signs</em> <em>is</em> <em>1.0</em> <ins>bind</ins> <strong>numpy.copysign</strong>
<em>leastSigned</em> <em>is</em> (<em>least</em> <strong>numpy.copysign</strong> (<em>least</em> <ins>of</ins> <em>signs</em>)) <ins>of</ins> <strong>ravel</strong></code></pre>

The first fold finds the smallest value. The other replaces each value
with `-1.0` or `+1.0` and finds the smallest sign. If any sign was
negative, so is the result. This defines `numpy.min` on nonempty Float64
arrays without NaNs or a selected axis.

[`numpy.minimum`](../tests/trials/primitive-basis/pair-min.mojj)
lines up the two arrays and takes the `numpy.min` of each pair. Negating
both inputs and the result gives `numpy.maximum`. The named minimum
still uses native code when the right input contains a signaling NaN
to preserve floating-point exception flags.

We can also [skip NaNs](../tests/trials/primitive-basis/skip-minimum.mojj)
using ordinary minimum. Replace each NaN with positive infinity so it
cannot beat a number. If every value is NaN, take the minimum of the
original array to keep the first NaN's payload. That gives us
`numpy.nanmin` for a whole array. Negate before and after it to get
`numpy.nanmax`.

## How much can we build from less-than?

On bits, only zero is less than one. So `less bind 1` flips a bit.
Now compare the flipped left bit with the right bit. The only way
the comparison succeeds is if both original bits were one.

<pre data-mojj="mojj"><code><strong>and</strong> <em>is</em> ((<strong>less</strong> <ins>bind</ins> <em>1</em>) <ins>of</ins> <strong>left</strong>) <strong>less</strong> <strong>right</strong>
<strong>nand</strong> <em>is</em> (<strong>less</strong> <ins>bind</ins> <em>1</em>) <ins>of</ins> <strong>and</strong>
<strong>or</strong> <em>is</em> <strong>nand</strong> <ins>bind</ins> (<strong>less</strong> <ins>bind</ins> <em>1</em>)
<strong>nor</strong> <em>is</em> (<strong>less</strong> <ins>bind</ins> <em>1</em>) <ins>of</ins> <strong>or</strong></code></pre>

The named gates check that the participating inputs are bits. For
ordinary numbers, `less reflex` swaps the two inputs to get `greater`.
To test equality, first ask whether neither input is smaller. That
alone would also accept NaN, so [the equality definition](../src/mojj/_recipes.mojo)
checks that both inputs are ordered.

<pre data-mojj="mojj"><code><em>ordered</em> <em>is</em> (<strong>less</strong> <ins>bind</ins> <em>_</em>) <strong>or</strong> (<em>0</em> <ins>bind</ins> <strong>less</strong>)
<em>bothOrdered</em> <em>is</em> <strong>and</strong> <ins>bind</ins> <em>ordered</em>
<em>sameByOrder</em> <em>is</em> (<strong>less</strong> <strong>nor</strong> <strong>greater</strong>) <strong>and</strong> <em>bothOrdered</em></code></pre>

The underscore means positive infinity. Every number except positive
infinity is below it, and positive infinity is above zero. NaN fails
both tests. We can also build negative infinity by negating the positive
one. That leaves just one infinity in the basis.

| Word | Definition | Reading |
| --- | --- | --- |
| <code data-mojj><strong>unequal</strong></code> | `(less bind 1) of equal` | Flip the equality bit. |
| <code data-mojj><strong>numpy.isnan</strong></code> | `unequal reflex` | Is the value unequal to itself? |
| <code data-mojj><strong>numpy.isposinf</strong></code> | `equal bind _` | Is the value positive infinity? |
| <code data-mojj><strong>numpy.isneginf</strong></code> | `equal bind (negate _)` | Is it negative infinity? |
| <code data-mojj><strong>numpy.isinf</strong></code> | `numpy.isposinf or numpy.isneginf` | Does it equal either infinity? |
| <code data-mojj><strong>numpy.isfinite</strong></code> | `numpy.isinf nor numpy.isnan` | Is it neither infinite nor NaN? |

With a single input, `reflex` feeds it to both sides. That's also how
`plus reflex` doubles a number and `times reflex` squares it. Longer
pipelines use the same few connections. `numpy.std` is `numpy.sqrt of
numpy.var`, and `scipy.special.expit` is `numpy.reciprocal of increment
of numpy.exp of numpy.negative`.

To get the sign of an integer, start with its nonzero bit and subtract
twice its negative bit. For `_8 0 5`, that gives `_1 0 1`. Multiply the
original numbers by those signs to get `8 0 5`. This is the Int64 body
of `numpy.absolute`, written `right numpy.multiply sign`. The smallest
Int64 wraps back to itself.

To [add a vector to a matrix](../tests/trials/primitive-basis/broadcast-arithmetic.mojj)
with `numpy.add`, line up the axes from the right. Adding `10 20 30`
to a matrix with three columns adds 10 to the first column, 20 to the
second and 30 to the third. Once the pairs are chosen, use `plus`.
The same pairing works for `numpy.subtract`, `numpy.multiply` and
`numpy.divide`. Their words are `minus`, `times` and `divide`.

Division takes two Float64 inputs. The other three accept two Float64
inputs or a pair of integers, where a mask can supply one integer as
zero or one. Two masks add by `or` and multiply by `and`. Subtraction
rejects two masks. If any integer result overflows, the name retries
the whole operation with [wrapping arithmetic](../tests/trials/lean-rewrite-checks/README.md#multiplying-broadcast-pairs).
This also explains `numpy.square`, which uses `numpy.multiply reflex`.

For a whole array, [`numpy.all`](../tests/trials/primitive-basis/truth-reductions.mojj)
is `(and insert) of (unequal bind 0) of ravel`. Flatten the array,
ask which values are nonzero, then combine those bits with `and`.
The empty list gives true. To get `numpy.any`, negate each input,
apply `numpy.all`, then negate the result.

To count nonzero entries, sum those same bits. A one-item sum leaves
its bit unchanged, so adding zero converts the result to an integer.

<pre data-mojj="mojj"><code><em>countNonzero</em> <em>is</em> (<strong>plus</strong> <ins>bind</ins> <em>0</em>) <ins>of</ins> <strong>sum</strong> <ins>of</ins> (<strong>unequal</strong> <ins>bind</ins> <em>0</em>) <ins>of</ins> <strong>ravel</strong></code></pre>

With a selected axis, `numpy.all` and `numpy.count_nonzero` use native
reductions so the other dimensions survive.

## How do two functions share one correction?

The [log sigmoid](../tests/trials/primitive-basis/log-sigmoid.md)
uses an exponential whose input is always zero or negative. That keeps
the exponential from overflowing. Subtract the same correction on both
sides of zero.

<pre data-mojj="mojj"><code><em>negativePart</em> <em>is</em> <strong>numpy.minimum</strong> <ins>bind</ins> (<strong>negate</strong> <em>0.0</em>)
<em>correction</em> <em>is</em> <strong>numpy.log1p</strong> <ins>of</ins> <strong>numpy.exp</strong> <ins>of</ins> <strong>numpy.negative</strong> <ins>of</ins> <strong>numpy.absolute</strong>
<em>logSigmoid</em> <em>is</em> <em>negativePart</em> <strong>minus</strong> <em>correction</em>
<em>softplus</em> <em>is</em> <strong>numpy.negative</strong> <ins>of</ins> <em>logSigmoid</em> <ins>of</ins> <strong>numpy.negative</strong></code></pre>

At `1000.0` the correction rounds to zero. Starting from negative zero
keeps the log sigmoid negative even there. For NaNs, the named log
sigmoid keeps the native result bits and exception flags.

## What actually runs?

Consider `numpy.sum of (numpy.isinf nor numpy.isnan)`. The definition
explains which values to count. The compiler can recognize the phrase
and [count directly in one pass](CLI.md#count-finite-values-without-a-mask).
The reference path still evaluates the written operations for comparison.
A name also owns its input checks, ranks, description and errors. An
integer overflow in `square` should still identify `square`.

The 35 dependencies describe this set of definitions. Asking how few
operations suffice for [encoded computation](PRIMITIVE-BASIS.md#how-small-can-an-encoded-computational-basis-be)
or how many public words can be [replaced everywhere by a fixed expression](PRIMITIVE-BASIS.md#how-much-can-fixed-inline-substitution-remove)
changes the question. The latter has to preserve behavior even inside
another phrase at the parser's depth limit.
