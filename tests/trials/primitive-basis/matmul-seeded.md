# Seed the portable matrix-product accumulation

[matmul-seeded.mojo](matmul-seeded.mojo) supplies the positive-zero seed
missing from the reversed contraction in [matmul-open.md](matmul-open.md).
It evaluates this point-free dyad as one `Expr`, with optimization both
enabled and disabled:

```text
sumFromLeft is (plus reflex insert) of reverse of (0.0 bind append)
pairedSum is sumFromLeft of times
seededMatmul is ((pairedSum rank 1) table) transpose
```

Read the last line as “table each left row against the transposed right
rows, using their seeded sum of paired products.” `rank 1` selects the
rows; `table` supplies the independent left-row frame. The final two-verb
hook applies `transpose` only to the right argument. For shapes `[m,k]`
and `[k,n]`, the result has shape `[m,n]`. There is no host-prepared
index tensor, per-row setup loop, or native matrix product inside the
realization.

For products `p0, p1, p2`, the seed and reversal produce
`[p2, p1, p0, +0.0]`. Right-folding swapped addition computes
`((+0.0 + p0) + p1) + p2`, with the same operand order as the native
accumulator. Keeping `reflex` makes that order explicit rather than
relying on commutativity. For `k = 0`, the list contains only `+0.0`.
Empty row or column frames retain the corresponding `[m,n]` shape.

The comparison domain is well-formed contiguous rank-two Float64
operands with equal inner extents and finite values, products, and
partial sums. Intermediate shapes and storage must be representable
and allocatable. Compile with `--fp-mode contract=off`: the phrase first
materializes rounded products and then adds them, matching the
uncontracted [`matmul_native`](../../../src/mojj/matmul.mojo) kernel.
This is a bounded value derivation. It does not reproduce the public
rank/dtype guards, malformed-storage failures, resource limits, or
NaN-payload behavior across platforms.

The native sweep compares dtype, rank, dimensions, length, and every
Float64 atom bit against `matmul_native` and `matmul`. Every automatic
dispatch case has `m*k*n < 40*40*40`, the current native crossover.
Both `Expr` settings are checked against the native result, and the
inputs are checked for mutation. Its fixtures are:

- All 64 shapes with `m`, `k`, and `n` from 0 through 3, covering every
  combination of empty contraction and empty result axes.
- Five more shapes: fixed kernels 4 and 8, plus `[3,33]` by `[33,7]`,
  `[33,3]` by `[3,5]`, and `[2,3]` by `[3,33]`. Their deterministic
  finite values include inexact decimal products and negative zero;
  the rectangles cross each tiled dimension and SIMD tails.
- Seven independent answers: a rectangular product, cancellation,
  mixed signed zeros, one and two negative-zero products, a zero-length
  contraction, and an inexact-product contraction witness.

The controls pin why both changes matter. Ordinary `dot` gives `1.0`
for `[1.0, 1e16, -1e16]` against three ones; native accumulation gives
`+0.0`. Reversing the unseeded paired products repairs that example,
but both it and `dot` still return `-0.0` when every product is `-0.0`.
The seeded phrase returns the native `+0.0`. Separate controls show
that the phrase accepts Int64 matrices and Float64 vectors rejected by
both native entry points, so the stated rank and dtype restrictions
are part of the domain.

The contraction witness starts with `-1.0`, then adds
`(1 + 2^-27) * (1 - 2^-27)`. Rounding that product first gives `1.0`
and a final `+0.0`; a fused multiply-add for the second step gives
`-2^-54`. The independent zero expectation catches that contraction
boundary. The trial does not enable contraction or exercise a provider,
and makes no equivalence claim for either setting. It makes no
performance claim.

[The Lean model](../lean-rewrite-checks/SeededMatmul.lean) checks the
entire shaped result for arbitrary dimensions. It keeps addition and
multiplication as separate functions and needs no algebraic laws. Equality
includes the order of both operands in every call. The model also checks
that the 32-wide tiles visit each contraction index once in ascending order.
The connection to parsed verbs, empty-frame prototypes and generated
machine code is manual.

Run the standalone trial from the repository root:

```sh
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/matmul-seeded.mojo
```

The grouped `.mojj` display task does not run this `.mojo` sweep.
