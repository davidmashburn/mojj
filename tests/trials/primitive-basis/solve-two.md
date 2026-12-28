# A pivoted two-row solve

[solve-two.mojo](solve-two.mojo) derives the two-row, vector-RHS case of
[`solve`](../../../src/mojj/solve.mojo) from existing point-free expressions.
Mojo passes named intermediates, checks the domain, and compares results. All
pivot arithmetic, row ordering, elimination and back-substitution happen in
`Expr` stages; the constructed side never calls a solve primitive.

Append each RHS atom to its coefficient row with `append rank 1 0`. The
augmented rows are `[a00, a01, b0]` and `[a10, a11, b1]`. Choose whether to
exchange them with:

```text
(greater bind 0) of ((abs of head of tail) minus (abs of head of head))
```

The ordinary comparison word has a relative tolerance, while the native
solver uses strict `>`. Subtracting the two finite nonnegative magnitudes
first and comparing that difference with zero preserves the strict ordering,
including adjacent Float64 values. A zero difference keeps the first row.
Using this Bool as the left argument of `rotate` chooses the row order.

Call the reordered rows `top = [p, q, r]` and `bottom = [c, d, s]`. The named
stages read as follows:

| Stage | Expression | Result |
| --- | --- | --- |
| Factor, on `top` and `bottom` | `(head of right) divide (head of left)` | `m = c / p` |
| Products, on `m` and `top` | `left times (behead of right)` | `[m*q, m*r]` |
| Residuals, on `bottom` and products | `(behead of left) minus right` | `[d - m*q, s - m*r]` |
| Last solution, on residuals | `tail divide head` | `x1 = (s - m*r) / (d - m*q)` |
| First solution, on `top` and `x1` | `((tail of left) minus (((1 bind gather) of left) times right)) divide (head of left)` | `x0 = (r - q*x1) / p` |

Append `x0` to `x1` for the vector result. The products are rounded before
subtraction, and each division is an actual division. This follows the
native two-row loop in `solve.mojo`; a determinant formula, reciprocal
multiplication, or dividing the terms before subtracting changes the
floating-point computation.

The adapter rejects a zero first pivot before dividing, a zero Schur pivot
before back-substitution, and nonfinite factorization or solution values.
It checks finiteness before reporting a zero second pivot, matching the
public solver's error priority for finite inputs. These checks are host
guards, rather than an expression-level derivation of exception behavior.

## Comparison domain

Inputs have valid owned Float64 storage, `A` has shape `[2, 2]`, and `b` is a
length-two vector. All input values are finite. Successful equality also
requires nonzero rounded pivots, finite intermediate factorization and
solution values, successful allocations, and `--fp-mode contract=off`.
Subnormal values and signed zeros are included. At size two, the current
automatic-dispatch threshold of 48 keeps `solve` on its native algorithm.

This is a derivation of that bounded algorithm, not a conditioning or forward
error guarantee. It does not cover larger or empty systems, matrix RHSs,
mutated/inconsistent noun storage, other dtypes, provider arithmetic,
contraction, or resource-limit equivalence. The wrapper enforces the size,
rank, dtype and finiteness restrictions; it assumes valid owned storage.

Eight fixtures compare dtype, rank, dimensions, length and every result bit
with `solve` in both `Expr` modes, and check inputs remain unchanged. Their
independent answers cover no interchange, a zero leading diagonal, a larger
negative pivot, an observable exact-magnitude tie, adjacent unequal
magnitudes, least-subnormal direct division, signed zeros, and the written
back-substitution grouping. The two rounded answers are supplied as fixed
Float64 bits. In the tie case, interchanging rows would change the first
answer from `0.44999999999999996` to `0.45000000000000007`.

Controls in both modes require the same rejection messages for zero first
and second pivots, a rounded-zero second pivot, intermediate overflow,
solution overflow, NaN input and Int64 input. For `e = 2^-27`, the matrix
`[[1, 1+e], [1-e, 1]]` has a nonzero mathematical determinant, but the
separate product `(1-e)*(1+e)` rounds to one and the second pivot becomes
zero. This pins the uncontracted residual grouping. Separate size and RHS
rank controls show successful `solve` calls outside the trial's boundary
being rejected by its adapter.

Run from the repository root:

```sh
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/solve-two.mojo
```

The grouped `.mojj` display task does not run this `.mojo` trial. No timing
comparison was made.
