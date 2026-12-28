# Joining pairs and selecting by mask

[join-select.mojo](join-select.mojo) uses two simple array operations
on cells. `append` extends a leading axis. `laminate` creates one.
To place the join after the first `k` axes, keep those axes as the
frame and apply the operation to every pair of corresponding cells.

| Inputs | Typed call | Phrase |
| --- | --- | --- |
| Two arrays | Concatenate along the first axis | `append` |
| Two arrays | Concatenate along axis 1 or 2 | `append rank _1` or `append rank _2` |
| Two nouns | Concatenate after flattening | `(ravel of left) append (ravel of right)` |
| Two equal shapes | Stack along a new first axis | `laminate` |
| Two equal shapes | Stack along a new axis 1 or 2 | `laminate rank _1` or `laminate rank _2` |
| Two equal shapes | Stack along a new last axis | `laminate rank 0` |

The subscript in `rank _2` means “use two fewer axes than the input
rank.” This leaves two frame axes, independent of the input rank. The
trial compares these phrases to [two-input joins](../../../src/mojj/numpy_join.mojo)
on rank-three arrays. It includes all nine dtype pairings, unequal
concatenation lengths, and a zero extent in each position. The inputs
must already satisfy the native shape rules. For example, append may pad
a ragged result where a native join rejects the input. No validation
equivalence or arbitrary-length input list is claimed.

## Where

For `numpy_where(mask, x, y)`, build the two choices for each atom,
then use each Boolean as the index into the corresponding pair.

```text
pairs is y (append rank 0) x
mask (gather rank 0 1) pairs
```

Index zero selects `y`, index one selects `x`. No arithmetic touches
either value. The [typed API](../../../src/mojj/numpy_where.mojo)
takes three nouns, so the adapter passes the intermediate noun from
one dyad to the next. The trial covers same-shaped operands with scalar
extension, Boolean masks and same-dtype branches. General trailing-axis
broadcasting is outside this construction. A leading-frame match under
rank need not be a valid trailing-axis broadcast.

Both parts assume valid owned storage, representable intermediate sizes
and successful allocation. The checks compare shape, storage type, and
every atom, including signed zeros and NaN bits, in both evaluation modes.

```sh
pixi run mojo run -I src -I tests tests/trials/primitive-basis/join-select.mojo
```
