# Put the constants on the left

If the reader already has a particular antiderivative and wants numbers,
an ordinary dyad suffices. If the reader wants Mojj to find the
antiderivative or remember an unresolved choice across calls, it does not.

Run each poem from a Mojj checkout at `a65aa6b5`, substituting this
directory's absolute path for `$here`.

```sh
pixi run mojj run "$here/constants.mojj"
pixi run mojj run "$here/batch.mojj"
```

## Solve once and sample

In [constants.mojj](constants.mojj) the hooks `plus square` and
`minus square` evaluate and undo the same offset. The point (3, 11)
gives 2, the value at 5 is 27, and changing 2 to 99 leaves the trip
from 3 to 5 at 16.

For a second integral of identity, supply the particular solution
$x^3/6$. The modifier `jet` pairs a verb with its derivative. Differentiate
the cube before dividing both outputs by six because the current scalar
rule rejects a bound division. At 6 the pair is [36, 18]. Subtracting it
from the requested [42, 19] leaves a line with value 6 and slope 1 there.
Moving the line to zero gives [0, 1], in intercept, slope order. The
member gives [42, 7.5, 0] at [6, 3, 0]. Both [2, 0] and [0, 1] give
approximately 3.333333333333333 at 2. A value alone cannot choose.

## One repeated index expresses sharing

[batch.mojj](batch.mojj) uses `dot` against [1, x]. Each row supplies
a line, and `table` tries every row at both points. Only the last index
changes between the two routing matrices.

| Gather indices | Lines | Values at 0 and 3 | First row minus second |
| --- | --- | --- | --- |
| [[0,2],[1,2]] | [[8,4],[3,4]] | [[8,24.5],[3,19.5]] | [5,5] |
| [[0,2],[1,3]] | [[8,4],[3,5]] | [[8,24.5],[3,22.5]] | [5,2] |

This is a useful interface for a sweep. One index chooses whether to
reuse a slope. No identity allocator, context or binding table is involved.
The relationship lasts only as long as the routing. Gathered rows carry
no proof of sharing. Two separately anchored children can silently choose
incompatible slopes. The [family proposal](../../plans/symbolic-phrases.md)
can detect that conflict through a shared binding table.

The last call in the first poem deliberately supplies [1, 99, 2]. Using
`head` and `tail` silently skips 99 and returns 11.5. Prefer the dot
product for vectors, and check input shape at an API boundary. Neither
poem constructs primitives from integrands, diagnoses partial constraints,
or supplies checked rational arithmetic. Even the cube is formed before
division. These examples test selected numeric inputs only.
