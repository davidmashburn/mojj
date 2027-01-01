# Scans, differences and reductions

[scan-reductions.mojj](scan-reductions.mojj) derives the bare, one-argument
forms of `numpy.cumsum`, `numpy.cumprod`, `numpy.sum`, `numpy.prod`,
`numpy.diff` and `numpy.ptp` on the domains below. The optimizer recognizes the four
integer phrases and the range fork. The other constructions here are
executable examples.

| Word | Phrase | Domain |
| --- | --- | --- |
| `numpy.cumsum` | `integerCumsum` | Int64 and Bool, any rank |
| `numpy.cumprod` | `integerCumprod` | Int64 and Bool, any rank |
| `numpy.sum` | `integerSum` | Int64 and Bool, any rank |
| `numpy.prod` | `integerProduct` | Int64 and Bool, any rank |
| `numpy.cumsum` | `floatCumsum` | Float64, any rank |
| `numpy.cumprod` | `floatCumprod` | Float64, any rank |
| `numpy.prod` | `floatProduct` | Float64, any rank |
| `numpy.diff` | `numericDiff` | Int64 and Float64, rank at least one |
| `numpy.diff` | `booleanDiff` | Bool, rank at least one |
| `numpy.ptp` | `floatRange` | Nonempty Float64, any rank |

Each scan and whole-array reduction first ravels the input. The scans
therefore return a vector, including a length-one vector for a scalar.
The reductions return a scalar. Empty scans return a typed empty vector;
empty sums return Int64 zero; empty products return one of the input's
numeric result type. Bool sums, products and scans return Int64.

## Widen once, then wrap

```text
integerAtoms is (plus bind 0) of ravel
integerSum is (numpy.add insert) of (append bind 0) of integerAtoms
integerProduct is (numpy.multiply insert) of (append bind 1) of integerAtoms
integerCumsum is (integerSum prefix) of ravel
integerCumprod is (integerProduct prefix) of ravel
```

Read `integerSum` as “ravel, turn Bool into integers, append zero, and
reduce by wrapping addition.” Adding zero to an Int64 is safe even at
either extreme. The seed gives the empty reduction an identity and makes
a singleton Bool produce Int64. For products, append one instead.

`insert` folds from the right. That is sufficient here because addition
and multiplication modulo 2^64 are associative. `prefix` applies the
whole-array reduction to each nonempty prefix, in order. These phrases
retain `numpy.add` and `numpy.multiply` as leaves; they do not establish
wrapping arithmetic from checked `plus` and `times`.

This distinction is observable. On `9223372036854775807 1`, checked
`plus insert` raises overflow while `numpy.sum` returns
`_9223372036854775808`. On `9223372036854775807 2`, checked `times insert`
raises while `numpy.prod` returns `_2`. The trial checks both wrapping
operations, Bool singleton and empty cases, and flattening across rows.

The compiler recognizes the full trees above, including the widening
step, the seed's type and value, and both ravels in a scan. For Bool or
Int64 input it can replace repeated prefix reductions with a single pass
over the flattened atoms. An explicit axis has different shape semantics.
Float64 input follows the written phrase because neither reassociation
nor an extra zero is harmless in general. For example, the right fold of
`1e16 _1e16 1.0` gives zero and the left fold gives one.

[SeededScans.lean](../lean-rewrite-checks/SeededScans.lean) proves the
four lane identities for arbitrary lengths. [Mojo checks](../../test_recipes.mojo)
compare written and optimized calls, including empty shapes, malformed
storage and Float64 inputs outside the replacement domain.

## Keep floating accumulation in order

```text
sumFromLeft is (plus insert) of reverse
productFromLeft is (times insert) of reverse
floatCumsum is (sumFromLeft prefix) of ravel
floatCumprod is (productFromLeft prefix) of ravel
floatProduct is productFromLeft of (append bind 1.0) of ravel
```

Reversing the data makes the right fold evaluate `c op (b op a)`.
For the symmetric operations addition and multiplication, this has the
left fold's association: the first two original atoms combine before
the third. This does not derive a left fold for an arbitrary dyad.
The scan starts with the first atom, preserving a leading negative zero.
The full product starts at `1.0`, matching the reduction's identity and
its empty result. The reduction words also supply typed empty identities
when `prefix` requests a prototype. Operand swapping makes no claim about
signaling-NaN behavior or NaN payload bits.

A plain `plus insert prefix` is not a floating scan. For
`1.0e16 _1.0e16 1.0`, its last prefix gives `0.0`, while the left-ordered
scan gives `1.0`. Similarly, a right-fold product of
`1.0e308 1.0e308 0.0` gives zero, while the left-ordered scan overflows
before multiplying by zero and ends in NaN. Both order-sensitive inputs
are checked against the native scans.

The floating sum is deliberately absent from the reduction rows.
`numpy.sum` uses a pairwise algorithm on contiguous data; neither a
generic left fold nor a generic right fold reproduces that algorithm.
Even a singleton distinguishes the naive right fold: `numpy.sum _0.0`
adds the positive-zero identity and returns `0.0`, whereas
`plus insert ravel _0.0` retains `_0.0`.

## Compare adjacent items on each last-axis row

```text
checkedDiff is (behead minus curtail) rank 1
numericDiff is (behead numpy.subtract curtail) rank 1
booleanDiff is (behead unequal curtail) rank 1
```

Behead supplies the next atom and curtail supplies the previous atom.
The fork subtracts previous from next. `rank 1` repeats that operation
on every last-axis vector, preserving the surrounding frame. Last-axis
lengths zero and one both become zero; empty frames retain the correct
shortened cell shape. Bool differences ask whether adjacent values
changed, so they keep Bool dtype.

For numeric rows the name starts with `checkedDiff`, which reuses ordinary
subtraction. For `_9223372036854775808 9223372036854775807`, checked
`minus` overflows. The name falls back to the native kernel and returns
`_1`, just as `numericDiff` does. For Boolean rows the name uses
`booleanDiff`. The two bits in `1 0 equal 1` differ, so the answer is
`True`. Subtraction would give integer `_1`.
Both cases are covered by the trial. A scalar is excluded: the phrase
can promote it into a cell, while native `numpy.diff` rejects it.

The compiler can also go from a written fork to `numpy.diff`.
For nonempty arrays it recognizes `checkedDiff` on Float64,
`numericDiff` on Float64 or Int64, and `booleanDiff` on Bool.
This leaves integer overflow visible in `checkedDiff`.
Scalars and empty arrays keep the written rank behavior, including
the construction of a prototype row for an empty frame.
The [floating-point probe](predicate-status/difference.mojo) compares
bits and exception flags for both subtraction phrases, including a
signaling NaN alone in a row where no subtraction takes place.

## Subtract the extrema

```text
floatRange is numpy.max minus numpy.min
```

For bare `numpy.ptp`, subtract the whole-array minimum from its maximum.
The trial includes signed zero, a scalar, a matrix and infinities. This
keeps `numpy.max` and `numpy.min` as leaves. Both require Float64 and reject
an empty whole-array reduction, matching the tested domain boundary.
The [recipe tests](../../test_recipes.mojo) also compare the original
fork with the native implementation, including NaN payloads, errors and
matching explicit axes. The trial itself uses the bare form.

These domains assume the phrase's intermediate cells fit in memory.
In particular, `rank 1` can materialize a prototype row for an empty
frame. Native `numpy.diff` can return a shape with zero rows and a huge
last dimension without allocating that row; the phrase need not succeed
on the same resource limit. The checked empty-frame cases use small cells.

No phrase here claims the explicit-axis or `keepdims` APIs. Flattening
a matrix before a scan also joins the end of one row to the start of
the next, unlike `numpy.cumsum axis 1`. The prefix scans repeat a
reduction for every prefix, requiring quadratic arithmetic work and
temporary prefix storage. They establish a construction, not a speedup.

Run the strict REPL and compiled checks with:

```sh
pixi run test-primitive-basis-grouped tests/trials/primitive-basis/scan-reductions.mojj
pixi run test-primitive-basis-compiled --exact tests/trials/primitive-basis/scan-reductions.mojj
```

Both runners compare displayed values. The compiled run with `--exact`
also checks shape, dtype and every atom, including Float64 bits. The
fixtures do not cover arbitrary NaN payloads, malformed internal storage,
allocation failures or exception text.
