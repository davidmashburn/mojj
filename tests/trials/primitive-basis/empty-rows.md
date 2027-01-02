# Counting with empty rows

How can a language count before it has addition? Ask a list how long it
is, then append the answer. The [trial](empty-rows.mojj) uses four leaves
for a nonnegative scalar count. The [parser report](phrase-ledger/outputs/witnesses.md)
bills `shape`, `reshape`, `append` and monadic `insert`. It finds no literal.

```mojj
emptyRows is (identity append (shape of shape)) reshape shape
grow is right append (shape of right)
countUp is (grow insert) of (emptyRows append shape)
```

Take the scalar 3. Its shape is the empty Int64 vector. The shape of
that vector is the one-element vector `[0]`. Append it to 3 to get the
dimensions `[3, 0]`. Reshaping the empty vector to those dimensions gives
three empty rows. Append one more empty row to start the right fold.

| Rows processed | Accumulator | Shape to append next |
| ---: | --- | --- |
| 1 | `[]` | `[0]` |
| 2 | `[0]` | `[1]` |
| 3 | `[0, 1]` | `[2]` |
| 4 | `[0, 1, 2]` | done |

For zero the extra row is the only row. It returns the empty Int64
vector, exactly the type that `iota` requires.

## Signed axes

For a signed extent, first count up to its absolute value. Shift each
entry by `min(extent, −1) + 1` and take absolute values. For −3 the
shift is −2, so the list becomes `[−2, −1, 0]` and then `[2, 1, 0]`.
For a positive extent the shift is zero. The trial also combines these
digits into grids by building the last axis first, including a grid
with a zero-width middle axis.

[RowCounter.lean](../lean-rewrite-checks/RowCounter.lean) checks the
ordered Int64 counts and connects the signed result to
[AxisDigits](../lean-rewrite-checks/AxisDigits.lean). It assumes the
row layout. The [grid proof](../lean-rewrite-checks/SignedGridFold.lean)
starts from those digits.

## Limits

The four-leaf count covers `countUp` on nonnegative integer scalars.
The signed extension and grid assembly use additional words. The trial
requires representable intermediate shapes and enough memory for every
result. For example, adding a row to `[Int64.MAX, 0]` overflows the leading
extent. Repeated append also copies a growing list. Use the native
`iota` for large counts.

Run `pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/empty-rows.mojj`
to compare every displayed noun and assignment with unoptimized evaluation
and check the displayed pairs for shape, dtype and exact values.
