# Rank-generic transpose by integer gather

This row-8 trial uses one unchanged staged Mojj derivation for varying input
rank. It validates the axis permutation and constructs all strides,
coordinates, and gather indices from two inputs: `source` and an axis list
`axes`. There is no transpose, swapaxes, moveaxis, equivalent permutation
operation, host-supplied map, or rank/permutation-specific candidate branch.

The construction follows the existing
[rank-three axis-list trial](transpose-axis-list-rank3.md),
[row-major algorithm](transpose-nd-algorithm.md), and
[counting rules](../../../docs/PRIMITIVE-BASIS-COUNTING.md).
It replaces the algorithm's coordinate-peeling loop with array data and exact
integer boundary counts. No language blocker was encountered for this staged
construction. This does not claim a single expanded dyadic verb fits the
parser's node limit.

## Read the candidate

The [actual CLI trial](transpose-gather-generic.mojj) repeats these exact
sentences in every fixture block:

```text
sourceShape is shape source
axisRange is iota times insert shape sourceShape
normalAxes is axes gather axisRange
axisCounts is plus insert normalAxes (equal table) axisRange
checkedUnit is (1 minus times insert 1 equal axisCounts) gather 1
sourceStrides is behead times insert suffix (sourceShape append checkedUnit)
outShape is normalAxes gather sourceShape
outStrides is behead times insert suffix (outShape append 1)
sourceSteps is normalAxes gather sourceStrides
sites is iota times insert outShape
starts is 0 equal outStrides (residue table) sites
counts is (plus insert prefix rank 1) starts
coordinates is outShape residue (counts minus 1)
sourceIndices is plus insert sourceSteps times coordinates
derived is outShape reshape sourceIndices gather ravel source
```

Read it as: normalize the axes, require each source axis exactly once, then
find the source strides; order the output dimensions by the axis list; mark
and count each output stride's starts; wrap those counts into each axis's
coordinates; weight by the corresponding source strides, sum, gather, and
restore the output shape.

For rank `r`, `shape sourceShape` is the one-element vector `[r]`, so its
product gives `r` without adding `tally` to the leaf set. `axisRange` is
`0..r-1`. Gathering it normalizes axes in `[-r, r)` and rejects any outside
that range. The equality table has shape `[len(axes), r]`; summing its rows
counts occurrences of each normalized axis. Requiring every count to equal
one enforces both length and uniqueness, including signed duplicates such as
`1 _1` at rank two.

`times insert 1 equal axisCounts` is one exactly when that requirement holds.
The scalar gather selects index zero on success and index one, which is out
of bounds, on failure. Its Boolean result `checkedUnit` (displayed as `True`
by the CLI) supplies the stride seed `1`, so validation is part of the
candidate's data dependencies. For rank zero,
only the empty axis list can pass normalization; the empty count vector's
product is one. Validation uses shape and axis data even when `source` has
zero atoms. No special case, sort, host predicate, or new word is needed.

For shape `S`, suffix products of `S append 1` are the total size followed by
the row-major strides. `behead` removes the total size, including for rank
zero: `[1]` becomes a typed empty stride vector. If `p[j]` names the source
axis at output position `j`, then `D = p gather S` and
`sourceSteps[j] = product(S[p[j]+1:])`.

Let `N = product(D)` and `o[j] = product(D[j+1:])`. `sites` lists `0..N-1`.
For nonempty data, the `r`-by-`N` Boolean table `starts` marks exactly the
multiples of `o[j]` in each row. An inclusive prefix sum gives
`counts[j,t] = floor(t/o[j]) + 1`. Subtracting one and taking residue by
`D[j]` gives the mixed-radix coordinate
`c[j,t] = floor(t/o[j]) % D[j]`. This is a mathematical floor: the candidate
uses neither `floor` nor `divide`. `rank 1` applies the prefix sum to rows of
this table; it does not depend on the source rank or need a computed rank
operand. Atomic prefix agreement extends each dimension or source step over
its corresponding row.

The reduction over rows computes
`sourceIndices[t] = sum(c[j,t] * sourceSteps[j])`. Its vector shape ensures
that the final reshape retains no unwanted cell axes. For `S = 2 3 4` and
`axes = 2 0 1`, the output shape is `4 2 3`, source steps are `1 12 4`,
and the first six indices are `0 4 8 12 16 20`.

An empty extent gives `N = 0`, so the tables have zero columns and the gather
control is an empty Int64 vector. Singleton coordinates are zero. For rank
zero, the tables have shape `0 1`; the empty sum over rows yields the single
index `0`, and the empty output shape restores a scalar. These all use the
same sentences. The replay asserts Int64 source/output strides, coordinates,
and gather controls even on empties; the boundary markers are Boolean.

## Count and scope

Under the counting contract, this is a **19-leaf upper bound including
permutation validation**, with **14 named intermediate nouns, one result,
and two input nouns**:

| Billed meanings | Count |
| --- | ---: |
| Monadic `shape`, `behead`, `iota`, `ravel` | 4 |
| Dyadic `times`, `append`, `gather`, `equal`, `residue`, `plus`, `minus`, `reshape` | 8 |
| Modifiers `insert`, `suffix`, `table`, `prefix`, `rank` | 5 |
| Distinct Bool literals `0` and `1` | 2 |
| Total | 19 |

`rank 1` consumes the same literal spelling/value as the other uses of `1`;
its parsed literal is Boolean before the rank conjunction reads its integer
value. Repeated words and literals bill once. Naming, application, grouping,
and splitting across assignments are free wiring. Fixture construction,
permutation enumeration, type assertions, and oracles are outside the
candidate. Both `insert` and `table` are billed separately under the existing
word-based counting convention. The count is not a minimum-basis result.
Validation adds **zero leaves** to the previous valid-permutation fragment:
it reuses `shape`, `iota`, `times`, `insert`, `gather`, `equal`, `table`,
`plus`, `minus`, and the already billed literals. It adds four intermediate
nouns and a `len(axes)`-by-`r` equality table. For a valid permutation,
validation compares `r²` pairs even when the source has zero atoms.
For a nonempty source with `N` atoms and positive rank `r`, the later
coordinate step sums prefixes of lengths 1 through `N` for each of the
`r` rows. Those prefixes contain `r * N * (N + 1) / 2` elements in total.
This follows from the [prefix implementation](../../../src/mojj/array_modifiers.mojo).
Wall time and peak memory remain unmeasured.

The stated input contract is a valid dense owned Bool, Int64, or Float64 noun
and an Int64 axis vector. Success requires that, after normalization of axes
in `[-r, r)`, it contains every source axis exactly once; otherwise the
candidate rejects. Rank zero takes the empty axis vector. Acceptance and
exact output equivalence are substantiated for the fixtures below, not every
representable shape, control, and atom value. Resource and overflow behavior
are excluded.

## Scoped replay and evidence

Implementation base: `22c231d3c2a1fde5a262fed953dd633132e798cb` plus changes to
these four trial files; pinned Mojo 1.1.0, `--fp-mode contract=off`, imports
from `src`. All commands run from the repository root:

```sh
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/transpose-gather-generic.mojj
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/transpose-gather-generic.mojo
python3 tests/trials/primitive-basis/transpose-gather-generic-check.py
python3 tests/trials/primitive-basis/transpose-gather-generic-check.py --cli-controls
```

The CLI file contains 3 source blocks and 6 result displays, each comparing
`derived` with the separate oracle `axes transpose source`. It includes ranks
0, 3, and 5: an Int64 scalar, asymmetric Float64 data, and empty Bool data with
singleton axes. The axis lists include nonnegative and negative spelling.
The oracle display is never bound into candidate data. Broader rank, empty-axis,
singleton-axis, and dtype coverage comes from the typed replay below.

The three-block CLI check exited **0** on 2026-12-11:

```text
derived check: 3 block(s), 6 compared result(s) match
```

| CLI fixture | Observed matching output |
| --- | --- |
| Float64 shape `2 3 4`, axes `2 0 1` | Shape `4 2 3`, all 24 displayed values agree |
| Int64 scalar `7`, empty axes | Scalar `7` |
| Bool shape `2 0 3 1 2`, axes `_1 2 _5 3 1` | Empty shape `2 3 2 1 0` |

CLI checks establish displayed equality; exact dtype and atom-bit checks come
from the typed replay.

The [typed replay](transpose-gather-generic.mojo) uses `Session` and `evaluate`
on the exact candidate sentences before calling **`numpy_transpose(source,
axes)`**. The host constructs fixtures and enumerates axis controls; it does
not compute or supply candidate strides, coordinates, or gather indices.
Each success comparison asserts dtype, dimensions, length, and every atom,
including scalar atoms. Float64 equality is by UInt64 bits. A separate input
bit-membership check ensures that each unique Float64 fixture atom appears
exactly once, independently of the oracle's copying implementation.

| Rank | Shapes with every permutation checked |
| --- | --- |
| 0–3 | Every shape with extents `0..3` (85 shapes total) |
| 4 | Every shape with extents `0..2`, plus asymmetric `2 3 4 5` (82 shapes) |
| 5 | `2 1 3 1 2`, all ones, and five shapes with one zero and all other extents two (7 shapes) |
| 6 | `2 1 1 2 1 1`, all ones, and six shapes with one zero and all other extents two (8 shapes) |

These are 182 distinct shapes and 546 typed source fixtures. For each
permutation, rank one uses nonnegative and all-negative spelling; ranks
2–6 use nonnegative, all-negative, and alternating-sign spelling. Rank zero
has one empty control. This is not an exhaustive enumeration of all `2^r`
signed spellings. Two additional rank-16 shapes contribute six typed fixtures:
`2 1 1 1 1 1 1 3 1 1 1 1 1 1 1 2`, and that shape with axis 8 empty.
The nonempty shape checks axis reversal and a negative seven-axis rotation;
the empty shape checks that rotation.

Int64 fixtures include `Int.MIN`, `Int.MAX`, and both signs of `2^53 + 1`.
Float64 fixtures include both zeros, both infinities, signed quiet NaNs with
distinct payloads, a signalling NaN, the smallest positive subnormal, and
finite half-integers. Bool fixtures contain both values. The largest tested
source has 120 atoms; the highest tested rank is 16.

The typed replay exited **0** on 2026-12-11:

```text
Verified shapes: 182 ; typed inputs in exhaustive-permutation sweep: 546
Comparisons: 80892 ; empty: 60453 ; with negative axes: 53922
Complete atoms checked: 102279 ; Float64 equality and input preservation are bitwise
Control sweep: 29775 ; both accept: 351 ; both reject: 29424
```

The [audit](transpose-gather-generic-check.py) independently reconciles fixture
counts, checks all 3 CLI bodies against each other, this document, and the
typed replay, and audits the literal/word set and noun dependencies. It
exited **0**:

```text
Exact parity: 3 CLI blocks, documentation, and typed replay share all 15 candidate assignments
19 billed leaves (+0 for validation); 14 intermediate nouns + result; 2 inputs; no forward dependencies
Leaves: 0, 1, append, behead, equal, gather, insert, iota, minus, plus, prefix, rank, ravel, reshape, residue, shape, suffix, table, times
Fixture census: 546 full-permutation inputs + 6 rank-16 inputs; comparisons/empty/negative/atoms: (80892, 60453, 53922, 102279)
Control census: 21 typed inputs; total/accept/reject: (29775, 351, 29424)
```

## Invalid controls and remaining limits

The new typed control sweep independently calls `numpy_transpose` after the
candidate, compares acceptance, and checks dtype, shape, length, and every
atom on success (Float64 by bits). For ranks 0–3 it enumerates every axis
vector of length `0..r+1` with values in `[-r-1, r]`. This includes every
signed valid permutation, too few/many axes, duplicates with matching or
different signs, and both out-of-range boundaries. Sources are the scalar,
shapes `2`, `2 3`, `2 3 4`, and their first-axis-empty variants, in all three
dtypes: 21 typed inputs, 351 acceptances and 29,424 rejections. These controls
are additional to the 80,892 valid comparisons counted above.

The audit's `--cli-controls` mode also runs **20 controls through `bin/mojj`**,
using the exact audited validation prefix and fixture-only source/axis data.
It checks each case separately by output markers, with 3 acceptances and 17
rejections. Four fresh five-case sessions bound incremental REPL compilation.
All controls are Int64 vectors, including singleton and empty lists.
Representative rejection cases are:

| Source shape | Axis list | First rejecting stage |
| --- | --- | --- |
| `2 3` | `0`, empty, `0 1 1` | Occurrence-count guard (wrong length) |
| `2 3` | `0 0`, `1 1`, `1 _1`, `_2 0` | Occurrence-count guard (duplicate normalized axis) |
| `2 3` | `0 2`, `_3 1` | Normalization gather (out of range) |
| Scalar | `0`, `_1` | Normalization gather (no axes exist) |
| `2 0 3` | Empty, `0 1`, `0 1 2 2`, `1 _2 0` | Occurrence-count guard despite empty source |
| `2 0 3` | `0 1 3`, `_4 1 2` | Normalization gather despite empty source |

Successful CLI controls include a signed rank-two permutation, scalar empty
axes, and signed axes of an empty rank-three source. The full three-block
CLI file separately verifies complete candidate results. The CLI continues
after errors, so the control harness stops each prefix at its expected gate;
it never evaluates dependent sentences using a stale failed binding. The
CLI sessions' exit status is 1 as expected for scripts containing rejections;
the checking harness exits **0** after verifying every case:

```text
Actual CLI validation: 20 controls; 3 accept; 17 reject at the intended gate
```

The candidate accepts a rank-65 singleton noun with a signed identity
permutation. The typed reference rejects ranks above 64. In a reused
`Session`, catching an assignment error and continuing can also reuse the
previous value of `checkedUnit`. After a valid run, duplicate axes `[1, 1]`
then produced a spurious 3-by-3 result in a native session probe. A fresh CLI
run rejected the invalid program. A reused CLI probe timed out before its
final display, so that last behavior is verified only through `Session`.

Error text differs from the oracle; no diagnostic equivalence is claimed.
Non-Int64 controls, non-vector controls, malformed storage, dimensions outside
the listed fixture set, integer overflow, allocation failure, and invalid
controls outside the enumerated cases remain unverified.

Confidence is high for the reported finite fixture domain: exact CLI sentence
parity and complete typed comparisons support it. A failing replay on any
claimed fixture would change that conclusion. The mathematical construction
generalizes over rank, but the sweeps are not an exhaustive proof over every
rank, dimension, or atom bit pattern. No automatic-optimization or performance
claim is made.

Verification covered the scoped native and CLI trials on macOS. Full core,
demo, package, Linux and broad primitive-basis checks were skipped for this
trial.
