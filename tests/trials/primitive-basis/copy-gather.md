# Copy rows by counting completed runs

```mojj
ends is plus insert prefix
sites is iota of (plus insert)
itemIndices is plus insert of (ends (less_equal table) sites)
copyItems is (itemIndices of left) gather right
```

With counts `2 0 1`, the first row fills two positions, the second fills
none, and the last fills one. A row is finished when its cumulative count
is at most the output position. Both of the first two rows finish at
position 2, so the count jumps straight from zero to two.

| Row end | Site 0 | Site 1 | Site 2 |
| --- | ---: | ---: | ---: |
| 2 | 0 | 0 | 1 |
| 2 | 0 | 0 | 1 |
| 3 | 0 | 0 | 0 |
| Source index | 0 | 0 | 2 |

The [trial](copy-gather.mojj) gathers these indices from the right
argument. Each selected item keeps its trailing shape and atom bits.
The compiler can skip the table and emit runs directly for a nonnegative
Int64 count vector matching the leading extent of a nonscalar source.
It validates both buffers and conservatively bounds the number of sites
and table cells by `Int.MAX // size_of[Int]()`. If a guard or native
operation fails, the original verbs determine the result or error.

Why check counts before replacing the phrase? With counts `_1 2` on two
rows, the table still selects the second row. With counts `1 0` on three
rows it selects the first row. Native copy rejects both. Even when the
source has no columns, the written expression still needs room for the
vector of output positions.

[CopySites.lean](../lean-rewrite-checks/CopySites.lean) proves equality
for natural counts and arbitrary row width in a list model.
[CopyCapacity.lean](../lean-rewrite-checks/CopyCapacity.lean) checks the
signed count guard, every intermediate prefix sum and the byte limits.
[CopyTable.lean](../lean-rewrite-checks/CopyTable.lean) connects the
row-major comparisons and Int64 column sums to the same gather result.
One source row needs no addition. Its Boolean result converts to an
integer when gather reads the index.

The [typed replay](copy-gather.mojo) compares both compiler modes, native
copy and independent row repetition for 1,089 matrices, including NaN
payloads and zero-width rows. For 1 through 64 source rows it also calls
the guard just below, at and above the table limit. No large allocation
is required. The proofs assume valid input storage and leave allocation,
the destination size check and the compiler implementation outside the model.
