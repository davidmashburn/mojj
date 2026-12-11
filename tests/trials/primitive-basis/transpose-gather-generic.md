# Rank-generic transpose by integer gather

This row-8 trial uses one unchanged staged Mojj derivation for varying input
rank. It constructs all strides, coordinates, and gather indices from two
inputs: `source` and an axis list `axes`. There is no transpose, swapaxes,
moveaxis, equivalent permutation operation, host-supplied map, or
rank/permutation-specific candidate branch.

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
sourceStrides is behead times insert suffix (sourceShape append 1)
outShape is axes gather sourceShape
outStrides is behead times insert suffix (outShape append 1)
sourceSteps is axes gather sourceStrides
sites is iota times insert outShape
starts is 0 equal outStrides (residue table) sites
counts is (plus insert prefix rank 1) starts
coordinates is outShape residue (counts minus 1)
sourceIndices is plus insert sourceSteps times coordinates
derived is outShape reshape sourceIndices gather ravel source
```

Read it as: find the source strides; order the output dimensions by the axis
list; mark and count each output stride's starts; wrap those counts into each
axis's coordinates; weight by the corresponding source strides, sum, gather,
and restore the output shape.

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

Under the counting contract, this is a **19-leaf upper bound on the verified
valid-permutation fragment**, with **10 named intermediate nouns, one result,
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

The stated input contract is a valid dense owned Bool, Int64, or Float64 noun
and an Int64 axis vector which, after normalization of axes in `[-r, r)`,
contains every source axis exactly once. Rank zero takes the empty axis
vector. Success and exact output equivalence are substantiated for the
fixtures below, not every representable shape and atom value. Resource and
overflow behavior are excluded.

## Scoped replay and evidence

Implementation base: `0149bb2a00cee7bbc88e8909133d5b95534a7225` plus these new
trial files; pinned Mojo 1.1.0, `--fp-mode contract=off`, imports from `src`.
All commands run from the repository root:

```sh
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/transpose-gather-generic.mojj
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/transpose-gather-generic.mojo
python3 tests/trials/primitive-basis/transpose-gather-generic-check.py
```

The CLI file contains 3 source blocks and 6 result displays, each comparing
`derived` with the separate oracle `axes transpose source`. It includes ranks
0, 3, and 5: an Int64 scalar, asymmetric Float64 data, and empty Bool data with
singleton axes. The axis lists include nonnegative and negative spelling.
The oracle display is never bound into candidate data. Broader rank, empty-axis,
singleton-axis, and dtype coverage comes from the typed replay below.

An initial 14-block CLI attempt was stopped after 27 minutes 46 seconds without
a completed checker result. That attempt is neither a pass nor a demonstrated
language failure. The final file keeps three representative CLI blocks while
the full typed sweep remains unchanged.

The final three-block CLI check exited **0** on 2026-12-11 in 123.30 seconds:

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
Invalid controls: 4 both reject; 4 candidate accepts / oracle rejects (outside domain)
```

The [audit](transpose-gather-generic-check.py) independently reconciles fixture
counts, checks all 3 CLI bodies against each other and the typed replay,
and audits the literal/word set and noun dependencies. It exited **0**:

```text
Exact parity: 3 CLI blocks and typed replay share all 11 candidate assignments
19 billed leaves; 10 intermediate nouns + result; 2 inputs; no forward dependencies
Leaves: 0, 1, append, behead, equal, gather, insert, iota, minus, plus, prefix, rank, ravel, reshape, residue, shape, suffix, table, times
Fixture census: 546 full-permutation inputs + 6 rank-16 inputs; comparisons/empty/negative/atoms: (80892, 60453, 53922, 102279)
```

## Invalid controls and remaining limits

The typed replay probes these controls on Int64 shape `2 3`:

| Axis list | Candidate | Native oracle |
| --- | --- | --- |
| `0 2`, `_3 1` | Reject | Reject |
| `0 0`, `0 1 1` | Reject (incidental source gather bounds) | Reject |
| `0`, empty list | Accept | Reject |
| `1 1`, `1 _1` | Accept | Reject |

The candidate does not validate permutation completeness or uniqueness.
Its error behavior is therefore not equivalent to the full public operation.
No diagnostic equivalence is claimed, including when both operations reject.
Non-Int64 controls, non-vector controls, malformed storage, dimensions outside
the listed fixture set, integer overflow, allocation failure, and all other
invalid cases remain unverified and outside this count's domain.

Confidence is high for the reported finite fixture domain: exact CLI sentence
parity and complete typed comparisons support it. A failing replay on any
claimed fixture would change that conclusion. The mathematical construction
generalizes over rank, but the sweeps are not an exhaustive proof over every
rank, dimension, or atom bit pattern. No automatic-optimization or performance
claim is made.

Only scoped trial commands were run. Full `pixi run test`, `pixi run demo`,
`pixi run package-smoke`, and broad primitive-basis sweeps were skipped because
there are no core, configuration, existing-trial, or backlog changes. No
external actions, commits, pushes, or delegation were performed. Integration
and any shared planning/backlog update belong to the parent.
