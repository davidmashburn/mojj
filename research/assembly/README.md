# Assembling a fixed set of results

Use **`(f laminate g) append h`** when three verbs return the same shape
and dtype and the caller wants an axis for the verbs. Read it as “make
two layers, then add the third.” For two arms stop at `f laminate g`.
These are phrase templates. The following are actual Mojj verbs.

```text
(right laminate square) append increment
((minimum insert) laminate sum) append (maximum insert)
```

The first sends `2 3 4` to three rows, `2 3 4`, `4 9 16`, and `3 4 5`.
The second gives `2 9 4`. On the matrix with rows `1 2 3` and `4 5 6`,
it gives the minimum, sum and maximum *by column* in a 3×3 array. Using
only append for that summary gives the same nine atoms in a vector.

## Which form earns its cost?

Ranked for a fixed leading axis and equal arms, with no new grammar.

1. **Laminate once, then append.** The first join makes the new axis.
   Append treats a result one rank lower as one more item. The tested
   three-arm verb uses two joins. Repeating the append step for additional
   equal arms is a proposed generalization.
2. **Itemize each arm and append.** The explicit version
   `laminate append ((laminate of square) append (laminate of increment))`
   makes each additional axis visible, at the cost of three monadic
   laminates and two joins. Both versions agreed with the strict model on
   six integer fixtures, including shapes 0, 2×0 and 0×3. Both permit
   ordinary append's fill and promotion rules.
3. **Check and assemble** when the contract must reject mistakes. In
   [the reference model](check.py), require at least one arm and identical
   shapes and dtypes. Prepend the arm count to that shape and copy atoms
   in arm order. This policy needs checks beyond the two joins. It is
   hypothetical and deliberately stricter than promotion. No punctuation
   is reserved for it. Brackets and commas already have verb readings.

Stitch and rank solve a different problem. On a vector, `right stitch square`
pairs each input with its square. On a matrix it joins corresponding rows.
The rank form `right (append rank _1) square` agreed across all fixtures.

| Pair of arms | Scalar | Vector of 3 | Matrix 2×3 | Empty 0×3 |
| --- | --- | --- | --- | --- |
| Laminate | 2 | 2×3 | 2×2×3 | 2×0×3 |
| Stitch or ranked append | 2 | 3×2 | 2×6 | 0×6 |
| Append | 2 | 6 | 4×3 | 0×3 |

## Cases where the distinction matters

* Nested laminate on the vector gives 2×2×3, including a row of zeros.
  Nested stitch happens to give 3×3 but interleaves the atoms, starting
  with `2 4 3`. Shape alone misses the difference.
* Replace `increment` by `behead` in the compact verb. The vector's last
  row becomes `3 4 0`. Scalar 3 gives just `3 9`. The strict model rejects
  both unequal shapes. In `head laminate right` the scalar head instead
  extends to an entire first row of twos on the vector.
* A half-unit shift causes Float64 promotion. Even `0 reshape 1` has a
  type. Its identity is Bool, its square and increment Int. The compact
  result is Int with shape 3×0. The model rejects the mixture. Using
  `0 reshape 2` makes all three arms Int. Empty reduction identities
  also matter. The empty vector summary is positive infinity, zero and
  negative infinity in Float64.

## Reproduce

From this planning worktree, with a Mojj clone containing commit
`a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e` and its installed default Pixi
environment, run the following command.

```sh
bash research/assembly/run.sh /absolute/path/to/mojj
```

[The driver](run.sh) exports just the committed source into a disposable
directory. [The probe](trial.mojo) compares every phrase with Mojj session
optimization enabled and disabled. [The checker](check.py) independently
checks all 119 results for dimensions, dtype and ordered values. The
finite atoms are exactly representable as Float64. Six homogeneous
triplets match both constructions and the model rejects 11 incompatible
or missing-arm examples.

On macOS arm64 with Mojo 1.1.0 (8189361e), `mojo build -O 1` and
`mojo run -O 1` gave byte-identical output. Phrase optimization agreed
on every fixture in both executions. This does not measure performance.

At compiler level `-O 0` a separate runner issue remains. A session
binding scalar Int 3 to `data`, evaluating `(right laminate square) data`
with default phrase optimization, and calling `display` was enough to
reproduce a `mojo run` crash even with a 64,000 KiB stack limit. The
same source compiled with `mojo build -O 0` returned `[3, 9]` at the
default 8,176 KiB limit. The cause is unknown. The normal driver skips
this crash case.
