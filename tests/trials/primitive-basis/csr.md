# CSR matrix–vector multiplication as array phrases

[csr.mojo](csr.mojo) compares a point-free phrase pipeline with the public
`jj.scipy_sparse_csr_matvec` in
[sparse_csr.mojo](../../../src/mojj/sparse_csr.mojo). The adapter converts the
four input lists to nouns and passes intermediate nouns between expressions;
it contains no host row traversal, sorting, duplicate aggregation, or sum.
Every fixture checks the native result against a stated answer, then compares
shape, Float64 storage, and every result bit in optimized and recursive modes.

```text
logicalPrefix is (tail of left) take right
rowMask is (curtail (less_equal table) (iota of tail)) and (behead (greater table) (iota of tail))
rowTotals is (((plus insert) of (0.0 bind append)) rank 1) of (times rank 1)
```

Apply `logicalPrefix` with `indptr` on the left to both `data` and `indices`.
Its count is the final row offset, so trailing capacity is discarded before
any column lookup or multiplication. Gather `x` at the clipped indices, then
multiply by the clipped data to obtain one contribution per stored entry.

For `indptr = 0 2 2 4`, `iota of tail` gives positions `0 1 2 3`.
The two tables compare each row's start and end with every position.
Their conjunction is:

```text
1 1 0 0
0 0 0 0
0 0 1 1
```

Apply `rowTotals` to that mask on the left and the contribution vector on the
right. `times rank 1` repeats the vector against each row cell, retaining its
entries in that row and replacing the others by zero. The rank-one fold sums
each row. Prepending `0.0` gives a Float64 positive-zero result even for an
empty row or a zero-length contribution vector. Repeated column indices remain
separate positions, and no sorting changes the storage order.

The comparison domain is valid CSR with at most 4096 logical entries, where
every used data value and every `x` value is an integer represented as Float64
with magnitude at most `2^20`, including signed zeros. A product has
magnitude at most `2^40`, and the sum of absolute products is at most `2^52`.
Thus every product and every partial sum is exact, whichever reduction
association is used. The native API's sequential FMA and this pipeline's
separately materialized products produce identical bits on that domain.
Ignored trailing data and column indices need not satisfy those value bounds.

The fixtures include unsorted duplicate columns, signed products, exact
cancellation, empty rows in every position, both magnitude/count boundaries,
zero columns, zero rows, zero stored entries, and unused capacity containing
NaN, infinity, and invalid indices. With no stored entries, the mask has shape
`rows 0` and the result is `rows` positive Float64 zeros. With no rows, the
result is a length-zero Float64 vector, even when storage capacity is nonzero.

This is a bounded construction, not a general replacement for the API:

- General Float64 data can differ even when inputs and results are finite.
  For `data = [-1, 1 + 2^-27]`, `indices = [0, 1]`, `indptr = [0, 2]`, and
  `x = [1, 1 - 2^-27]`, native FMA returns exactly `-2^-54`. The separate
  second product rounds to `1`, so the phrase returns positive zero. This
  counterexample is checked in both evaluation modes.
- The pipeline does not reproduce native validation. Inputs must already have
  nonnegative dimensions, `len(indptr) = rows + 1`, `len(x) = cols`, equal
  data/index lengths, `0 = indptr[0] <= ... <= indptr[rows] <= len(data)`, and
  `0 <= indices[j] < cols` for every used entry. Native CSR rejects used column
  `-1`; the phrase's gather wraps it to the last column. The trial checks that
  boundary explicitly. Independent `rows` and `cols` arguments are absent from
  the phrases; the adapter derives them from the input lengths for the native
  comparison.
- Noninteger values, nonfinite used values, and arithmetic outside the stated
  bound are excluded. Masking by multiplication would expose NaNs from
  contributions belonging to other rows. Native CSR never evaluates absent
  entries, including absent products with infinity.
- The mask uses `rows * logical_entries` space. Owned canonical noun storage,
  representable intermediate shapes, and successful allocation are assumed.
  No sparse-complexity, optimization, performance, or smallest-basis claim is
  made.

Run the standalone comparison from the repository root.

```sh
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/csr.mojo
```

This native `.mojo` file is not run by the grouped `.mojj` display task.
