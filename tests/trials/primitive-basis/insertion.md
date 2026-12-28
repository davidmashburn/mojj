# Insertion indices by counting smaller values

The [trial](insertion.mojj) expresses the default, left insertion point of
`numpy.searchsorted`: count the sorted values strictly smaller than each key.
An outer comparison makes one row per sorted value and keeps the keys' shape
inside each row. Inserting plus then sums those rows.

```mojj
integerInsertion is (plus insert) of (plus bind 0) of (less insert)
```

Adding zero promotes the Boolean comparison table to Int64 before
reduction. This preserves Int64 results even when the sorted vector has one
item and insertion returns its single comparison row without adding anything.
An empty sorted vector uses the additive identity and returns zeros with the
keys' shape. Integer comparisons avoid subtraction, including at Int64's
endpoints.

## Float64 order without comparison tolerance

Native search uses strict numeric order, treats both signed zeros as equal,
and puts every NaN after every non-NaN. Ordinary Mojj comparisons use relative
tolerance, so directly substituting `less` would merge nearby Float64 values.
Compare the difference with zero instead:

```mojj
strictFloatLess is (less bind 0.0) of minus
nanAfterNumber is (numpy.logical_not of numpy.isnan of left) and (numpy.isnan of right)
orderedFloatLess is (strictFloatLess or nanAfterNumber) rank 0
floatInsertion is (plus insert) of (plus bind 0) of (orderedFloatLess insert)
```

For distinct finite binary64 values, their exact difference has magnitude at
least the smallest subnormal, so rounding subtraction cannot turn it into
zero. Its sign gives strict order even if its magnitude overflows. Mojj's
relative comparison does not admit a nonzero value as equal to zero. Equal
infinities subtract to NaN and therefore compare false, as required for a
strict comparison. The second arm adds exactly the missing non-NaN-before-NaN
case. Two NaNs compare false.

The explicit `rank 0` makes the combined comparison an atomic cell verb for
the outer table. A fork alone reports whole-noun rank, which would let the
table pass the whole sorted vector to it rather than one sorted atom.

## Scope and evidence

Standalone `0` and `1` are Boolean literals in Mojj. Adding zero also
widens all-Boolean expected answers to Int64. Empty integer fixtures use
`reshape 2` to fix their dtype. Each source block contains the derived result, the native result, and an
independent expected Int64 noun. The fixtures cover duplicate integers,
Int64 endpoints, adjacent Float64 values near one, signed zeros, smallest
subnormals, infinities, NaNs at the end, singleton and all-NaN sorted vectors,
empty sorted vectors, scalar and shaped keys, and empty key frames. Large
opposite-sign Float64 values exercise subtraction overflow without changing
the insertion order.

These are successful-call constructions for ascending, owned Int64 or
Float64 vectors and keys of the same dtype. They cover the phrase word's
default `LEFT` side. The typed API's `RIGHT` option, malformed storage,
unsorted inputs, mixed dtypes, invalid sorted-array ranks, signaling NaNs,
exception text, and identical resource limits are outside this trial.
The native function expects sorted input but does not validate sortedness.

The [Lean proof](../copy-search-proof/Insertion.lean) shows that for any
key whose comparison column is a true prefix followed by a false suffix,
counting the true entries agrees with the binary search loop.
Checking each adjacent pair for a descent establishes that partition
for all keys. Lean checks the order laws for integers and the
[NaN-last binary64 model](../lean-rewrite-checks/FloatInsertion.lean).
The latter uses raw-bit order with tied zeros, as in the
[S/K construction](constructive/arrays.sk). The floating subtraction
used in this trial is outside the proof.

For Int64, [the table proof](../copy-search-proof/InsertionTable.lean)
covers the entire key frame. It relates row-major comparisons, promotion
and right-fold addition to binary search with signed midpoint arithmetic
under the same size and ordering guards as the recipe. It assumes valid
dense storage and models the operations by hand.

For an unsorted vector the equality can fail. On `2 0` with key `1`,
counting returns one while binary search returns two.

The construction materializes a comparison table whose atom count is the
product of the sorted-vector length and key count. Native binary search
avoids that table. This is a derivation, with no performance claim.

Source review used [native ordering and shape handling](../../../src/mojj/numpy_searchsorted.mojo),
[Mojj comparison tolerance](../../../src/mojj/predicates.mojo),
[outer-table and rank behavior](../../../src/mojj/array_modifiers.mojo),
and [insertion reduction](../../../src/mojj/verbs.mojo). The grouped
check matched all 81 displayed results across 27 source blocks.
The exact run also checks each result against the written phrase
with substitutions disabled.

## Reproduce

```sh
pixi run test-primitive-basis-compiled --exact --reference tests/trials/primitive-basis/insertion.mojj
pixi run test-primitive-basis-grouped tests/trials/primitive-basis/insertion.mojj
```

The compiled check compares complete result nouns, including dtype and
shape, with optimized and reference evaluation. The grouped check compares
every displayed result in each source block.
