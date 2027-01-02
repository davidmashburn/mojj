# From primitives to phrases

Start with a question about a list of numbers. What is their mean?
Here are the definitions as you would read them for one input.

```mojj
sum is plus insert
mean is sum divide #
```

Read the second line as “sum divided by tally.” With one input, `#`
means `tally`. With two it [has a different job](CLI.md#read-a-named-verb).
Both `sum` and `tally` receive the same input. For `2 4 9`, the sum is
15, the tally is 3, and the mean is 5.
There are no variables to thread through the two calculations.

## Where does the count come from?

```mojj
head is (0 bind gather) of (1 bind take)
tally is head of (append bind 1) of shape
```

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

```mojj
atomCount is tally of ravel
wholeMean is numpy.sum divide atomCount
deviations is right minus wholeMean
populationVariance is wholeMean of square of deviations
populationStd is numpy.sqrt of populationVariance
```

For the rows `1.0 2.0 3.0` and `3.0 4.0 5.0`, the six numbers sum to
18. Their mean is 3. The deviations are `_2 _1 0` and `0 1 2`, so their
squares sum to 10. Divide by 6 to get the population variance.

These steps explain `numpy.mean`, `numpy.var` and `numpy.std` for
nonempty finite Float64 inputs. The mean definition also works for
infinities and NaNs. Variance keeps its native rules for those inputs.
Both use native reductions for empty arrays and selected axes.

## What do the definitions use?

The [executable reference table](../tests/trials/primitive-basis/phrase-ledger/outputs/reference-bodies.md)
contains 80 definitions, 63 for one argument and 17 for two. Expand each
name until no further definition applies and count each distinct dependency
once for calls without a selected axis. That leaves **21 operations, 3 modifier forms and 9 typed literals**.
This count covers the written phrases. The evaluator still checks inputs,
pairs broadcast atoms and handles cases such as integer overflow.

The [reading order](../tests/trials/primitive-basis/phrase-ledger/outputs/reference-bodies.md#reading-order)
groups the definitions by the earlier words they need. For example,
`head` uses the basis directly, `tally` uses `head`, and `reverse` uses
both `tally` and `behead`.

The parser also expands familiar shorthand such as `sum` and `mean` before
evaluation. Those two spellings add nothing to the 80.

| Family | Operations left after expansion |
| --- | --- |
| Arithmetic and order | `minus`, `times`, `divide`, `less`, `min` with two arguments |
| Array structure | `shape`, `ravel`, `iota`, `transpose` with one argument, and `reshape`, `append`, `take`, `gather` with two |
| Numerical operations in the NumPy vocabulary | `copysign`, `floor`, `sqrt`, `cbrt`, `exp`, `log1p`, `i0` |
| NumPy reduction | `sum` |

The three modifier forms are reduction (`insert`) and applying a word
at a chosen cell rank (`rank` with one or two arguments). The literals
include the bits, minus one, floating-point constants and a two-entry
lookup table for angles. For example, `1` and `1.0` count separately because they
have different types. The [counting rules](PRIMITIVE-BASIS-COUNTING.md)
let us connect inputs and outputs freely with projections, composition,
binding, argument reuse or exchange, and trains such as `sum divide tally`.

## How can subtraction give us addition?

```mojj
reflect is _1 bind minus
addInts is reflect of ((reflect of left) minus right)
addFloats is left minus (negate of right)
```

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

## What else can we build?

A fixed argument can itself be a calculation. For example,
`halve` is `divide bind (1 plus 1)`. Both ones and the addition
are already available, so we need no extra constant for one half.

Trapezoidal integration builds on that average. At unit spacing, each
interval contributes the average of its two samples. Apply the same
[three steps](../tests/trials/primitive-basis/sampled.md) to each row.

```mojj
panels is halve of (behead plus curtail)
totalArea is numpy.sum of panels
rowArea is totalArea rank 1
```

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

```mojj
differences is (behead minus curtail) rank 1
changes is (behead unequal curtail) rank 1
```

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

```mojj
least is min insert
signs is 1.0 bind numpy.copysign
leastSigned is (least numpy.copysign (least of signs)) of ravel
```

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

```mojj
and is ((less bind 1) of left) less right
nand is (less bind 1) of and
or is nand bind (less bind 1)
nor is (less bind 1) of or
```

The named gates check that the participating inputs are bits. For
ordinary numbers, `less reflex` swaps the two inputs to get `greater`.
To test equality, first ask whether neither input is smaller. That
alone would also accept NaN, so [the equality definition](../src/mojj/_recipes.mojo)
checks that both inputs are ordered.

```mojj
ordered is (less bind _) or (0 bind less)
bothOrdered is and bind ordered
sameByOrder is (less nor greater) and bothOrdered
```

The underscore means positive infinity. Every number except positive
infinity is below it, and positive infinity is above zero. NaN fails
both tests. We can also build negative infinity by negating the positive
one. That leaves just one infinity in the basis.

| Word | Definition | Reading |
| --- | --- | --- |
| `unequal` | `(less bind 1) of equal` | Flip the equality bit. |
| `numpy.isnan` | `unequal reflex` | Is the value unequal to itself? |
| `numpy.isposinf` | `equal bind _` | Is the value positive infinity? |
| `numpy.isneginf` | `equal bind (negate _)` | Is it negative infinity? |
| `numpy.isinf` | `numpy.isposinf or numpy.isneginf` | Does it equal either infinity? |
| `numpy.isfinite` | `numpy.isinf nor numpy.isnan` | Is it neither infinite nor NaN? |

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

For `numpy.multiply`, first line up the axes from the right. A vector
of two numbers scales the two columns of a matrix. For each pair of
numbers use `times`. A single mask contributes zero or one to an
integer product. Two masks use `and`, so their result is still a mask.
If any integer product overflows, the name retries the whole operation
with [wrapping arithmetic](../tests/trials/lean-rewrite-checks/README.md#multiplying-broadcast-pairs).
This also explains `numpy.square`, which uses `numpy.multiply reflex`.

For a whole array, [`numpy.all`](../tests/trials/primitive-basis/truth-reductions.mojj)
is `(and insert) of (unequal bind 0) of ravel`. Flatten the array,
ask which values are nonzero, then combine those bits with `and`.
The empty list gives true. To get `numpy.any`, negate each input,
apply `numpy.all`, then negate the result.

To count nonzero entries, sum those same bits. A one-item sum leaves
its bit unchanged, so adding zero converts the result to an integer.

```mojj
countNonzero is (plus bind 0) of sum of (unequal bind 0) of ravel
```

With a selected axis, `numpy.all` and `numpy.count_nonzero` use native
reductions so the other dimensions survive.

## How do two functions share one correction?

The [log sigmoid](../tests/trials/primitive-basis/log-sigmoid.md)
uses an exponential whose input is always zero or negative. That keeps
the exponential from overflowing. Subtract the same correction on both
sides of zero.

```mojj
negativePart is numpy.minimum bind (negate 0.0)
correction is numpy.log1p of numpy.exp of numpy.negative of numpy.absolute
logSigmoid is negativePart minus correction
softplus is numpy.negative of logSigmoid of numpy.negative
```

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
