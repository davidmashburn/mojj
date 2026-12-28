# Apply a verb to everything outside a window

[outfix.mojj](outfix.mojj) constructs the dyadic arm of `suffix` using
the window selection already supplied by dyadic `prefix`. The same
construction handles overlapping windows and nonoverlapping chunks.

```text
modifier onKept u is (u of copy) rank 1 _
otherRows is ((unequal insert) reflex) of iota of tally
kept is left ((and insert) prefix) (otherRows of right)
without is kept (identity onKept) right
```

Number the leading items. Compare each index with every index, so row
`i` is true everywhere except at column `i`. A column survives a window
if it differs from **every** index in that window. For five items, the
window containing positions one and two gives

```text
1 0 1 1 1
1 1 0 1 1
---------
1 0 0 1 1
```

Each resulting mask is a vector. Rank pairs that vector with the entire
original noun. `copy` keeps the surviving leading items in order, then
`u` sees the complement. The trial uses identity, sum and reversal.
Negative widths can leave a short final chunk. Its complement is longer,
so assembly pads earlier results with zeros. Width zero keeps every
item at each of the `n + 1` boundaries by the empty conjunction identity.

The trial covers integer widths and nonscalar arrays, including empty
leading axes and empty trailing cells. With no windows, rank applies the
operand to a prototype made with an all-false mask. It therefore sees
zero leading items, as in [native outfix](../../../src/mojj/array_modifiers.mojo).
An oversized positive width can still require a large prototype for the
intermediate prefix. The index table alone needs quadratic space. This
is a derivation for small, well-formed inputs with successful allocation.
It makes no claim about equal resource limits, diagnostics, arbitrary
operand errors or evaluation costs.

See [reversed prefixes](suffix.md) for the monadic arm.

The [list proof](../copy-search-proof/Segments.lean) establishes the
complement for each start and width and lifts it over the two window
schedules. It also relates the mask to the copy lookup proof.
