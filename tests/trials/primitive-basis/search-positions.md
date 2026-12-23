# Insertion bounds from stable positions

For a sorted vector `x` and arbitrary keys `y`, how many entries in `x`
are strictly less than each key? Put the keys first, sort stably and
subtract the positions the keys would have occupied by themselves.
The [callable phrase](search-positions.mojj) does this without a search word.

```mojj
positions is numpy.argsort of numpy.argsort
keys is ravel of right
combined is positions of (keys append left)
keyPositions is (shape of keys) take combined
lowerBounds is (shape of right) reshape (keyPositions minus (positions of keys))
```

For example, take data `0 2 2 5` and keys `2 0 2`. In the combined
stable sort the keys occupy positions `2 0 3`, counting from zero. By
themselves they occupy `1 0 2`. The difference `1 0 1` counts one data
value below each 2 and none below 0. Both equal keys receive the same bound.

## Why this works

The first argsort is a permutation listing original indices in sorted
order. Sorting those distinct indices returns its inverse, the sorted
position of each original element. Inserting data never changes the
relative order among the keys. Each key moves one place for every data
element sorted before it. With keys first, stable ties place all equal
data after the key. With data first, they place all equal data before
it. To obtain upper bounds, replace `keyPositions` by
`(shape of left) drop (positions of (left append keys))` in the last
line. The upper variant tests the typed right-side option.

The two vectors have the same dtype, Int64 or Float64. Keep the source
sorted in ascending order. Both NumPy kernels tie the two signed zeros
and place all NaNs last, tied. The difference is between zero and the
source length inclusive. Raveling and restoring the key shape covers
scalar keys, empty frames and keys above rank 64. Only vectors go
through argsort. All concatenated vectors, positions and intermediate
storage must fit. This is a result equivalence on that domain.

The [native probe](search-positions.mojo) records two distinctions.
Boolean inputs work in the phrase but fail the typed kernel. For
unsorted data `2 0` with key 1, binary search currently returns 2 and
the count returns 1. The sorted-input precondition matters. The phrase
also sorts the entire input even for one key. Keep binary search in
production.

## Fewer leaves for dyadic transpose

In [the new transpose trial](transpose-positions.mojj), the keys are
the sorted boundaries from zero through the source rank. Their positions
by themselves are already known. Use those same boundaries to gather
the first positions from the combined inverse permutation and subtract
the boundaries. Adjacent differences give control counts just as in
[the previous construction](transpose-axis-order.md). The extra final
boundary counts all valid controls. With rank zero the one boundary
still yields an empty count vector.

Sum the tests for counts above one. Gathering that index from the scalar
one succeeds only for zero duplicate groups. This guard also runs for
empty source cells. It replaces the earlier product of comparisons with
two and avoids the literal two. Normalization, unmoved-axis order, the
[offset fold](transpose-offset-fold.md) and the outer rank lift are
unchanged.

The parser bills seven distinct leaves for each standalone search
phrase. Within transpose the argsort, gather, subtraction and addition
already occur elsewhere. The staged cell drops `numpy.searchsorted` D
and the literal 2, going from 23 leaves to **21**, or **23** including
rank. The axis calculation now sorts two vectors of length
`rank + 1 + number of controls`. It still takes linear auxiliary space,
but the combined vector and the offset fold impose size limits.
The [ledger](phrase-ledger/README.md) counts all three staged cells.
The full set of retained leaves already includes both removed leaves.

## Reproduce

Run from the repository root. The checker verifies that CLI expansion
agrees with the callable source, bills the stages and compares the [typed
cell](transpose-positions.mojo) with the authored stages. Both axis trials
run the [same payload and frame checks](transpose_axis_checks.mojo).

```sh
B=tests/trials/primitive-basis
pixi run --locked python3 -B "$B/search-positions-check.py" --transpose
pixi run --locked mojo run -I src "$B/search-positions.mojo"
pixi run --locked mojo run --fp-mode contract=off -I src "$B/search-positions.mojo"
DERIVED_CHECK=1 pixi run --locked test-primitive-basis-mojj "$B/search-positions.mojj" "$B/transpose-positions.mojj"
```

On macOS arm64 with Mojo 1.1.0 both floating-point modes matched both
sides on all 56 sorted vectors of length zero through five over −1, 0, 1
paired with all 121 query vectors of length zero through four on the
same alphabet. Eight more cases include both Int64 extremes, adjacent
integers around 2^53, empty and rank-65 keys, subnormals, infinities,
signed zeros and two NaN payloads.

The full staged transpose replay in each mode matched all 689 signed
control vectors (185 accepted results compared bit for bit), 16 extra
normalization and range probes, two huge empty cases including rank 65
and eight rank-frame cases. Both new scripts also passed through the CLI and the
grouped compiler with ten displayed results in five blocks.
