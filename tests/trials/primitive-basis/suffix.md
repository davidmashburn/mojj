# Suffixes from reversed prefixes

[suffix.mojj](suffix.mojj) constructs monadic suffix application from
`prefix`, `reverse` and `of`. For an operand `u` whose segment results have
a common dtype, the point-free body is

```text
modifier suffixByPrefix u is reverse of ((u of reverse) prefix) of reverse
```

Read this as “reverse the input, apply `u` after reversing each prefix,
and reverse the collected leading frame.” The inner reversal restores
each suffix's original item order before `u` sees it. This matters for
order-sensitive operands. With `minus insert`, right-folding the suffixes
of `1 2 3 4` gives `_2 3 _1 4`. Omitting the reversal inside `prefix`
would instead give `2 3 1 4`.

All three reversals operate on leading items, preserving their internal shape.
The `head` instance on a matrix therefore returns the original rows. The
`reverse` instance produces decreasing-length results, which `prefix`
assembles with the same trailing zero fill as native `suffix`. On a
three-by-two matrix, its result has shape `3 3 2`. On a scalar, both paths
promote the segment to a one-item vector before applying `reverse`, giving
shape `1 1`.

An empty leading axis calls the operand on the empty noun to obtain a
prototype. Prefixing a reversed empty noun reaches the same prototype for
these operands. A nonempty leading axis with a zero trailing width still
has a result frame. The trial covers vectors, matrices and rank-three
arrays, Bool, Int64 and Float64, scalar promotion, empty leading axes and
zero-sized trailing cells. The two explicit expected displays check the
subtraction order and the varying-length fill layout.

The common-dtype condition is material. In
[`_assemble`](../../../src/mojj/array_modifiers.mojo), an assembly with no
atoms retains the first result cell's dtype. The construction visits the
same suffixes in the opposite order before its outer reversal. Source
inspection therefore predicts a dtype difference for `plus insert` on a
Bool input of shape `2 0`. The two-item reduction produces an Int64 empty
cell, while the one-item reduction retains Bool. Native suffix assembly
starts with the former, and this prefix construction starts with the
latter. That counterexample is outside the successful paired examples.
This trial does not establish substitution for an arbitrary operand or
equivalence of error diagnostics and allocation limits.

The trial declares `suffixByPrefix` once and applies it to three operands.
The retained leaves are each selected operand, `prefix`, `reverse` and
`of`. Native `suffix` appears only in the reference calls.

The dyadic arm applies its operand to window complements. The separate
[outfix construction](outfix.md) uses a table of unequal indices and
dyadic prefix to build each complement in its original order.

The [list proof](../copy-search-proof/Segments.lean) establishes the
operand inputs and their order for any total function on lists. It stops
before result assembly, where the empty-cell dtype issue arises.
