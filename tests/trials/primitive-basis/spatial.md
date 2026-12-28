# Spatial distances as dyadic phrases

[spatial.mojo](spatial.mojo) compares five point-free phrases directly with
the corresponding public `jj.scipy_spatial_distance_*` functions in
[spatial_distance.mojo](../../../src/mojj/spatial_distance.mojo). Each
comparison evaluates `jj.Expr[phrase]` and
`jj.Expr[phrase, optimize=False]` on two Float64 vector nouns. It requires
a Float64 scalar with identical bits to the native result, including
signed zero, infinities and NaNs produced by division.

| Native suffix | Dyadic phrase | Comparison domain |
| --- | --- | --- |
| `cityblock` | `numpy.sum of numpy.absolute of minus` | Equal-length finite Float64 vectors, including empty vectors. |
| `braycurtis` | `(numpy.sum of numpy.absolute of minus) divide (numpy.sum of numpy.absolute of plus)` | Same; zero and overflowing denominators retain IEEE division. |
| `canberra` | `numpy.nansum of ((numpy.absolute of minus) divide (plus bind numpy.absolute))` | Equal-length Float64 vectors containing finite values, infinities or quiet NaNs; zero denominators are included. |
| `euclidean` | `sqrt of numpy.sum of square of minus` | Equal-length vectors whose coordinate differences are finite; empty vectors and overflow while squaring or summing are included. |
| `chebyshev` | `numpy.max of numpy.absolute of minus` | Nonempty equal-length finite Float64 vectors; differences may overflow to infinity. |

The choice of absolute value matters. On a single coordinate `-0.0`
against `+0.0`, Mojj’s `abs` keeps the negative sign because the value
is not below zero. Chebyshev would return `-0.0`. The typed operation
and `numpy.absolute` both clear the sign.

Read cityblock as “subtract, take magnitudes, sum.” Bray–Curtis divides
that total by “add, take magnitudes, sum.” The denominator is
`sum(abs(u + v))`, so opposite signed coordinates can give a zero
denominator even when both vectors are nonzero. It is not
`sum(abs(u) + abs(v))`.

In the Canberra phrase, `plus bind numpy.absolute` adds the two arguments'
magnitudes. Dividing each absolute difference by that sum produces a
term per coordinate. `numpy.nansum` replaces every NaN term with zero
in place before reducing, matching the native policy for `0/0` and
nonfinite coordinates. Removing those coordinates would change the
pairwise grouping. See [nan-reductions.md](nan-reductions.md) for the NaN replacement.
This trial retains `numpy.nansum` as a leaf.

The sums retain `numpy.sum` because the native metrics share its
[contiguous pairwise kernel](../../../src/mojj/_pairwise_sum.mojo).
Euclidean materializes the same rounded coordinate squares before the
sum and square root. The fixtures include lengths 7/8/9, 127/128/129 and
255/256/257, large and tiny terms, subnormals, signed zero, overflowing
differences, squared terms and totals. `optimize=False` checks the
written tree independently of phrase selection and lowering; it uses
the same primitive implementations.

These are bounded value derivations, not complete entry-point
substitutions. The executable pins three boundaries:

- A finite maximum value minus its negative overflows. Native Euclidean
  rejects the nonfinite difference, while its phrase returns infinity.
  A finite difference whose square overflows is accepted by both.
- For `[1, NaN, 7]` against zero, native Chebyshev ignores the later NaN
  and returns 7. Its phrase propagates NaN. Both reject empty vectors,
  with different error text.
- All five typed entry points reject unequal vector lengths before
  arithmetic. The phrases do not reproduce that shared guard or its
  error text. Higher-rank nouns, other dtypes, malformed storage and
  resource limits are outside this trial.

Cityblock, Bray–Curtis and Chebyshev are deliberately tested only with
finite input coordinates. No equality claim is made for their NaN
payloads or signaling NaNs. The nonfinite Canberra fixture uses quiet
NaNs; this is not an exhaustive bit-pattern sweep.

`sqeuclidean` remains excluded. Its native implementation uses
Accelerate `ddot` when available and otherwise accumulates with
sequential FMA. A separately rounded square followed by pairwise sum
does not reproduce either strategy in general. The square-sum inside
the Euclidean phrase does not establish a `sqeuclidean` replacement.
The trial makes no performance or smallest-basis claim.

Run the standalone native trial from the repository root.

```sh
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/spatial.mojo
```

This file is not a `.mojj` display trial, so the grouped `.mojj` task
does not run it.
