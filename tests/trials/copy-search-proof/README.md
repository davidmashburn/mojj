# Copy endpoint binary-search model

This standalone Lean 4.36.0 model follows the loop in
[`copy-reference/models.mojo`](../copy-reference/models.mojo): initialize
`lower = 0`, `upper = n`; while `lower < upper`, set
`middle = lower + (upper - lower) / 2`; when `endpoint middle <= query`, set
`lower = middle + 1`, otherwise set `upper = middle`; return `lower`.

`CopySearch.lean` uses natural numbers and structural recursion with `n` fuel.
The explicit invariant is `lower <= cutoff <= upper <= n`, a partition
`endpoint i <= query` iff `i < cutoff` on valid indices, and
`upper - lower <= remainingFuel`. Each active branch keeps the cutoff and
decreases the interval enough to preserve the fuel bound. Exhausting fuel
therefore implies the interval has collapsed, so the fuel is a termination
device rather than a change to the loop's result.

`monotone_partition` constructs a suitable cutoff for every query and finite
length of a monotone sequence. `search_first_strict_upper` proves that the result
is at most `n`, every earlier endpoint is at most the query, and the result's
endpoint is strictly greater than the query when the result is less than `n`.
Otherwise it returns `n`. Duplicate endpoints, empty input, exact boundaries
and queries beyond the last endpoint are included.

`prefixEndpoint` builds inclusive cumulative sums from arbitrary natural-number
counts. `prefix_monotone` and `prefix_search_correct` connect the search to these
endpoints without an assumed arbitrary cutoff. The infinite count function is
only read through its first `n` entries; a finite count list can be extended by
zeroes. The following proofs connect this result to the finite list model.

## From binary search to expanded indices

[CopyLookup.lean](CopyLookup.lean) imports both original models.
`endpoint_eq` proves that every endpoint the binary search can inspect equals
the corresponding element of the [cumulative list](../copy-interval-proof/CopyInterval.lean).
Both compute the sum of the first `i + 1` counts. The earlier endpoints
and the hit condition therefore characterize exactly the first matching
list index. The sentinel `counts.length` becomes `none`.

For every finite list of natural counts and every natural query,
`search_eq_expansion` proves

```lean
binaryLookup counts query = (expand counts)[query]?
```

`search_none_iff` proves that the lookup misses exactly when
`counts.sum ≤ query`. This includes all-zero counts, repeated endpoints
and exact boundaries. For example, counts `[0, 2, 0, 1, 0]` expand to
`[1, 1, 3]`. Query 2 must skip both endpoints equal to 2 and select row 3.

## Signed arithmetic

[CopyInt64.lean](CopyInt64.lean) models prefix accumulation, comparisons,
the difference and division in the midpoint, and the two updates with Lean
`Int64`. If the count sum, list length and query are each below 2⁶³,
`lookup64_eq_expansion` proves the same result as indexing the expanded list.
All inputs start as naturals. Each prefix is bounded by the checked total.
The active interval keeps the midpoint below the upper bound, so even the
incremented midpoint fits. Signed division of the nonnegative difference
agrees with natural division.

The sum bound matters. With a single count of 2⁶³ and query 0, the signed
endpoint wraps and lookup returns `none`. The natural model returns row 0.
The Mojo reference rejects an overflowing total in `result_shape` before
constructing endpoints. The checked examples also exercise the final valid
row and the first miss when the total is 2⁶³ − 1.

This verifies a model of vector counts on a nonscalar source. Fuel and
list indexing remain natural numbers. The proof does not verify the Mojo
translation, control conversion, shape or byte-count checks, memory
allocation, scalar extension or the compiler.

## Reproduction

Run from the repository root. The script uses the installed Lean 4.36.0
toolchain, accepts an absolute executable path in `LEAN`, and removes its
temporary module files on exit.

```sh
sh tests/trials/copy-search-proof/check.sh
pixi run mojo run --fp-mode contract=off -j 1 -I src tests/trials/copy-reference/run.mojo
```

On December 17 all four Lean files checked with warnings treated as errors.
The reported axioms were limited to `propext`, `Quot.sound` and
`Classical.choice`. The separate Mojo 1.1.0 sweep matched 439 acceptances
and 849 rejections, plus five anchors, 19 boundary comparisons, five rank
comparisons, map preflight, insertion and substitution controls.

## Count the rows below a key

[Insertion.lean](Insertion.lean) reuses the search loop for
[default insertion indices](../primitive-basis/insertion.md).
Fix one key. If the rows smaller than the key form a prefix,
`search_eq_count` proves that the left insertion point equals the
right fold of their Boolean indicators promoted to natural numbers.
The column can be empty, entirely true, or entirely false. A true
row becomes endpoint zero and a false row becomes one, so the loop's
test against zero advances exactly on the true rows.

`count_le` bounds every suffix sum by the suffix length. Consequently
the construction fits when the row count fits in signed Int64.

The optimizer checks that no row is smaller than the one before it.
`ascending_true_prefix` proves this local test gives the required
partition for every key under a strict weak order. Ties are allowed.
`int_search_eq_count` discharges the order laws for signed integers.
[FloatInsertion.lean](../lean-rewrite-checks/FloatInsertion.lean)
discharges them for a separate binary64 model. It assigns every NaN a
single key above positive infinity and assigns both zeros the same key.
This is the order used in the [S/K construction](../primitive-basis/constructive/arrays.sk).
The compiler shortcut currently accepts only Int64.

[InsertionTable.lean](InsertionTable.lean) checks the complete Int64
calculation on validated dense inputs. Each key indexes one column of a
row-major table. Promoting the comparisons before summing gives Int64
results even with zero or one row. Every partial count fits in Int64.
The proof checks the guarded table size and offsets, as well as each
signed midpoint and update in binary search. `recipe_eq_nativeLeft`
gives equality of the whole result, including the key frame.

The models leave the floating subtraction in the Mojj spelling, hardware
comparisons, physical allocation and parsing to separate checks.
Run `sh check.sh` here to check both comparators with the copy proofs.

## Stable sort

[StableSort.lean](StableSort.lean) pairs each key with a payload, such as
its position in the original vector. A right fold inserts each pair before
the first row whose key is greater than or tied with the new key. Earlier
ties therefore stay earlier.

`sort_correct` proves that the output is pairwise sorted, is a permutation
of the input, and retains the exact input subsequence for each class of
tied keys. The last condition holds even when tied keys have distinct bits.
The proof accepts any strict weak order, including the integer and binary64
models above and the Boolean order in this file. It covers the list
algorithm. It leaves the S/K evaluator and the native merge implementation
outside the proof.

## First minimum and maximum

[FirstExtremum.lean](FirstExtremum.lean) scans the tagged rows once.
On a nonempty list, `winner_first_optimal` locates the result at a
position where it strictly beats every earlier key and no later key
strictly beats it. A payload such as the flat input position therefore
comes from the first optimal row.

Reverse the comparison for maximum, then place NaNs before all numbers
in either direction. Given a strict weak order, both resulting orders
satisfy the same laws. The first NaN wins regardless of the remaining
rows. `min_max_earlyExit_eq_winner` proves that stopping at the first NaN
agrees with both full folds. This early-exit result needs no ordering
assumption. The model abstracts over the comparator and NaN test. The
[constructive checks](../primitive-basis/constructive/README.md#keeping-the-first-winning-position)
test selected concrete inputs separately.

[ExtremumBits.lean](ExtremumBits.lean) instantiates both directions for
binary64. The S/K comparison checks the incumbent for NaN first. The
reference stops at the first NaN and compares numbers by sign and
magnitude. For any nonempty list of 64-bit atoms, both models select
the same bits and payload. Tagging each row with its position makes the
winning payload equal to the number of preceding rows. This includes
ties between the two signs of zero and distinct NaN encodings. These
proofs cover pure list operations. They assume the correspondence to the
S/K definitions and leave index encoding, array traversal and native
execution to separate checks.

## Segments and complements

[Segments.lean](Segments.lean) takes a leading item to be an arbitrary
row and the operand to be any total function of a list of rows.
`suffix_by_prefix` gives the [reversed prefix construction](../primitive-basis/suffix.md)
in source order. `matrix_copy_eq_outfix` gives the [complement](../primitive-basis/outfix.md)
as the prefix before a window followed by the suffix after it. That
includes width zero and a clipped final chunk. `matrix_copy_lookup`
connects the resulting Boolean copy counts to the earlier search model.
The theorems stop at ordered lists of results. Array padding, dtype
selection and prototype calls for empty frames require separate checks.

## Finite floating-point remainders

Imagine writing both magnitudes as integer counts of the same tiny
unit, 2⁻¹⁰⁷⁵. Integer remainder then gives the magnitude of `fmod`,
and the dividend supplies its sign. The computation need never store
either enormous count.

[Fmod.lean](Fmod.lean) proves the recurrence. Given a working number
below twice the divisor, subtract the divisor if it fits. The remainder
is smaller than the divisor, so doubling it for the next exponent step
restores the starting bound. A normal divisor already has its leading bit
set. A subnormal divisor can be much smaller, so first feed the 53 dividend
bits into the same reduction, most significant first. The respective
limits are 2,046 and 2,099 trial subtractions. A signed 55-bit difference
suffices in either case.

[FmodPack.lean](FmodPack.lean) proves that restoring the leading bit takes
at most 52 shifts and that this bound is attained. The normalization stops
at the smallest effective exponent even if the leading bit is still clear.
`packedFiniteFmod_correct` gives a valid finite encoding with the exact
modulus magnitude and the original sign, including for zero. It assumes
valid effective exponents and a nonzero finite divisor. Its early return
repacks the magnitude, while the [S/K trial](../primitive-basis/constructive/README.md#finite-remainders)
can reuse the input bits.

[FmodBits.lean](FmodBits.lean) follows the fixed-width operations. The
trial difference fits in 55 signed bits, so its sign tells us whether
to restore the previous value. The exponent gap uses all 11 bits as an
unsigned number. Induction connects both reduction loops to the integer
recurrence. A final induction connects bit tests, shifts, decrements and
field packing to the normalized result, including the sign of zero.

[FmodFields.lean](FmodFields.lean) starts from two raw 64-bit patterns.
It extracts the fields, restores the implicit bit only for normals,
compares magnitudes and feeds the dividend bits in descending order
when the divisor is subnormal. For every finite pair with nonzero divisor,
`run_correct` proves that the output is finite, carries the dividend sign
and has exactly the scaled integer remainder as its magnitude. This
includes the early return when the dividend is smaller. These are
manually translated circuits. S/K execution, bitcasting and the native
implementation have separate tests.
