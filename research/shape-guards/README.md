# Reject unequal shapes before laminate

Ordinary words suffice for a two-arm fork. A useful diagnostic takes
more work than a Boolean test. Here are names for the expanded verbs
in [the native trial](trial.mojo).

```text
signature is iota of ((tally append (right append 0:)) of shape)
check is equal bind signature
checked is (left left check) laminate right
(right checked square) 2 3 4
(right checked behead) 2 3 4
```

The first fork gives rows `2 3 4` and `4 9 16`. The second fails with
`shape agreement failed: axis 1 has lengths 3 and 2`.

* For input shape `[m, n]`, the signature is an **empty** array of shape
  `[2, m, n, 0]`. The last zero prevents atom allocation in `iota`. The
  rank in front prevents a shorter shape from agreeing by prefix, even
  for `[2]` versus `[2, 0]`. Diagnostic axis 0 means rank. Subtract one
  from any other reported axis to locate it in the input.
* `equal` checks agreement even on empty arrays. The inner fork returns
  the left input after that check. The outer fork needs this value before
  it can call `laminate` (see `Fork.dyad` in `src/mojj/verbs.mojo`).
  Both arms still have to run. Bare laminate on shapes `[2, 0]` and
  `[0, 2]` made **eight zeros**. The guard rejected the pair.
* For a Boolean alone use `match bind shape`. Dimensions compare as exact
  integers, including zero-atom shapes with widths 2⁵³ and 2⁵³ + 1.
  The shorter guard `(complement of (match bind shape)) gather 0:`
  works in place of `check`, but says only `gather index out of range`.

**Equal shapes still allow promotion.** Pairing Bool with Int yields
Int even on empty vectors. The integer 9007199254740993 survived an
Int pair. Paired with 0.5 it rounded to 9007199254740992.0. Require
equal dtypes separately for the [strict model](../assembly/check.py).

In Mojo, `jj.numpy_stack([x.copy(), y.copy()])` already reports
`numpy_stack requires matching shapes`. It also promotes. Its NumPy
layout limits differ from laminate's. Two empty rank-64 inputs produced
rank 65 with guarded laminate and a dimension-limit error with stack.

## Reproduce

From this planning worktree, use a Mojj checkout with its default Pixi
environment already installed.

```sh
bash research/shape-guards/run.sh /absolute/path/to/mojj
bash research/shape-guards/run.sh /absolute/path/to/mojj --live
```

The [driver](run.sh) builds from a temporary export of commit
`a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e` by default. The second command
copies current source instead. Both passed on macOS arm64, Mojo 1.1.0
(8189361e), `mojo build -O 1`, with phrase optimization on and off.
The live run had local changes in `_recipes.mojo`, `arrays.mojo` and
`strings.mojo`. The compiler warned about unreachable code in
`strings.mojo`. The trial checks expanded expressions via `jj.Expr`,
without testing CLI name binding or measuring memory use.

All 169 ordered pairs of scalar, vector and matrix shapes with extents
0 through 2 gave 13 passes and 156 rejections per guard per mode.
Separate cases check axis diagnostics, identical atoms in different
shapes, mixed types, large integers, rank limits and actual forks.
