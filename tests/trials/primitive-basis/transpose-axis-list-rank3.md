# Rank-three transpose from an input axis list

This addresses row 8 of [derivation-backlog.md](derivation-backlog.md) on the
restricted domain of **rank-three dense owned Bool, Int64, or Float64 nouns and
the six permutations of the nonnegative axes `0 1 2`**. Axis controls are Int64
nouns / typed `List[Int]`, matching the native API. This is a trial, not a change
to the public implementation or the shared backlog.

Implementation checkout: `cfa6d1752d2d0ee9b318fab3b3b5201ba153d313` plus these
new files. Planning reference inspected:
`origin/project-planning` at `9d6b4c2195e03658f46d4a76bfb031f87573c15d`,
`plans/primitive-basis.md`, especially its counting contract and arbitrary-axis
follow-up under “Derive matrix transpose without a supplied map.” No remote
fetch was performed; these are the locally available refs.

## Read the construction

[The Mojj trial](transpose-axis-list-rank3.mojj) takes `source` and `axes` as
inputs. Only the axis list is supplied; every stride, dimension and gather
index is computed by the candidate.

For source shape `h w d`, flat row-major strides are `w*d d 1`.
Gather both the shape and those strides by `axes`. Call the results
`outShape = H W D` and `outStrides = R C K`. Then:

```text
rowOffsets    = (0 .. H-1) * R
columnOffsets = (0 .. W-1) * C
depthOffsets  = (0 .. D-1) * K
planeIndices  = rowOffsets (plus table) columnOffsets
sourceIndices = (ravel planeIndices) (plus table) depthOffsets
derived       = outShape reshape (ravel sourceIndices) gather ravel source
```

These ranges mean `iota` of the extent, including a typed empty vector for
extent zero. The first table has shape `H W`; flattening it preserves the
row-before-column order. The second table has shape `(H*W) D`. Each site selects
`row*R + column*C + depth*K`. Ravel the index table before gathering so the
selected atoms form a vector: Mojj reshape retains trailing cell axes from its
right argument. The final reshape then restores exactly `H W D`. Empty axes
use the same path: no division, remainder, float coordinate conversion, or
special empty branch. All map arithmetic is Int64 in the replay.

For the CLI fixture `shape = 2 3 4`, `axes = 2 0 1`, the candidate gathers
`outShape = 4 2 3` and `outStrides = 1 12 4`. Its first two rows of flat indices
are `0 4 8` and `12 16 20`; the next plane starts at `1`. No transpose,
swapaxes, moveaxis, or permutation-specific case occurs in the candidate.

The staged assignments are deliberate: session noun bindings retain computed
values between sentences. Plain `Expr[...]` does not bind session names, the
parser has a 64-node limit per phrase, and the CLI expands named verbs. This
trial does not claim a single compact dyadic train fits that limit. Parentheses
group the selected extents, table operands and final ravel; intermediate nouns
keep the ordering explicit. CLI trial files do not accept `#` comment lines,
so the explanation stays here. The native companion uses the same CLI session evaluator
and exact sentences, rather than recomputing the map with Mojo arithmetic.

## Accounting

Under [the existing rules](../../../docs/PRIMITIVE-BASIS-COUNTING.md), this is a
**13-leaf upper bound for this rank-three fragment**, with **12 named
intermediate nouns and one result binding**:

| Distinct billed meaning | Role |
| --- | --- |
| monadic `shape` | Observe source extents |
| monadic `head`, `behead`, `tail` | Select rank-three dimensions and strides |
| dyadic `times` | Build leading stride and scaled coordinate ranges |
| dyadic `append` | Assemble three source strides |
| literal `1` (Bool at the literal boundary) | Trailing unit stride; append promotes it to Int64 |
| dyadic `gather` | Reorder shape/strides and select source atoms |
| monadic `iota` | Generate integer coordinates |
| dyadic `plus`, modifier `table` | Cartesian sums of offset ranges |
| monadic `ravel` | Flatten the plane indices and source |
| dyadic `reshape` | Restore the permuted dimensions |

The 12 intermediates are `sourceShape`, `sourceDepth`, `sourceLead`,
`partialStrides`, `sourceStrides`, `outShape`, `outStrides`, `rowOffsets`,
`columnOffsets`, `depthOffsets`, `planeIndices`, and `sourceIndices`.
`derived` is the result. `source` and `axes` are the two inputs. Repeated uses
of a meaning bill once; `table` bills separately from `plus`; there is no
`insert` in this candidate. Naming, grouping and application are free wiring.
Fixture literals, host permutation enumeration, assertions, and references are
not candidate leaves. The host supplies no computed part of the map.

## Focused replay

Run from the repository root with the pinned Mojo 1.1.0 toolchain:

```sh
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/transpose-axis-list-rank3.mojj
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/transpose-axis-list-rank3.mojo
```

The CLI displays the staged candidate and the separate phrase oracle
`axes transpose source`. The [typed replay](transpose-axis-list-rank3.mojo)
evaluates those same candidate sentences for every permutation. Only then does
it call native **`numpy_transpose(source, axes)`** as an oracle. No oracle noun
is supplied to the candidate.

The typed fixture grid is all `5^3 = 125` shapes with extents `0..4` for each
of Bool, Int64 and Float64: 375 input nouns, each tested with all six controls
`012`, `021`, `102`, `120`, `201`, `210`. This includes every orientation of
asymmetric `2 3 4`, every singleton position, every zero-axis position, and
multiple singleton/zero axes. Each comparison checks dimensions, dtype,
length, and every atom. Float64 comparisons use UInt64 bitcasts and include
both zeros, both infinities, signed quiet NaNs with distinct payloads, a
signalling NaN, a subnormal, and finite half-integers. A separate input-bit
membership/count check prevents shared oracle copying from hiding a Float64
bit change (the fixture atoms have unique bit patterns).

Native replay on 2026-12-11 exited **0**, with:

```text
Verified axis-list rank-3 gather: 125 shapes x 3 dtypes x 6 permutations = 2250
Typed empty comparisons: 1098 ; complete atoms checked: 18000
Float64 equality is bitwise, including signed zeros and NaN payloads
Candidate: 13 distinct leaves; 12 intermediate nouns + result; 2 input nouns
```

CLI replay on 2026-12-11 exited **0**:

```text
shape [4, 2, 3] [0, 4, 8, 12, 16, 20, 1, 5, 9, 13, 17, 21, 2, 6, 10, 14, 18, 22, 3, 7, 11, 15, 19, 23]
shape [4, 2, 3] [0, 4, 8, 12, 16, 20, 1, 5, 9, 13, 17, 21, 2, 6, 10, 14, 18, 22, 3, 7, 11, 15, 19, 23]
derived check: 1 block(s), 2 compared result(s) match
```

At revision `99c4208`, six separate CLI runs used the same file and replaced
only the `axes` binding, once for each permutation of `0 1 2`. For each run,
an independent coordinate loop mapped every output coordinate back to the
source offset `12*row + 4*column + depth`. Both displays matched the expected
shape and all 24 Int64 values in order, for 12 displays and 288 atom comparisons.

The sentence-parity and leaf census were also run from the repository root:

```sh
python3 - <<'PY'
from pathlib import Path
import re
stem = Path('tests/trials/primitive-basis/transpose-axis-list-rank3')
lines = stem.with_suffix('.mojj').read_text().splitlines()
assignments = [tuple(s.split(' is ', 1)) for s in lines
               if ' is ' in s and not s.startswith(('source is ', 'axes is '))]
replay = re.findall(r'env.assign\("(\w+)", evaluate\["([^"\n]+)"\]\(env\)\)',
                    stem.with_suffix('.mojo').read_text())
assert assignments == replay
print(f'Exact sentence parity: {len(assignments)} assignments '
      f'({len(assignments)-1} intermediates + result)')
leaves = set('shape tail head behead times append gather iota plus table ravel reshape 1'.split())
seen, used = {'source', 'axes'}, set()
for name, sentence in assignments:
    tokens = set(re.findall(r'[A-Za-z][A-Za-z0-9]*|[0-9]+', sentence))
    assert not tokens - seen - leaves
    used |= tokens & leaves
    seen.add(name)
assert used == leaves
print(f'Phrase tokens reconcile to {len(used)} distinct leaves '
      f'with no forward dependencies: {", ".join(sorted(used))}')
PY
```

It exited **0**:

```text
Exact sentence parity: 13 assignments (12 intermediates + result)
Phrase tokens reconcile to 13 distinct leaves with no forward dependencies: 1, append, behead, gather, head, iota, plus, ravel, reshape, shape, table, tail, times
```

Earlier attempts failed before this final replay: the UInt64 fixture list
needed explicit `UInt64(...)` constructors; comment lines were rejected by the
CLI; and a table-shaped gather control made the final reshape retain a fourth
axis (`[0, 0, 0, 0]` versus `[0, 0, 0]` on the first empty). Raveling that
control fixes the shape semantics. The successful native replay above uses the
corrected sentences, not the earlier candidate.

## Limits

This is rank three with valid nonnegative permutation controls only. Negative
axes, duplicates, missing/extra axes, out-of-range or non-Int64 controls,
other ranks, malformed noun storage, resource exhaustion and integer overflow
were not checked. The candidate does not validate “exactly three distinct
axes”; native transpose does. It can therefore behave differently outside the
stated domain, and no error/diagnostic equivalence is claimed.

The fixtures exhaust the listed shapes and controls, not all atom values or
all representable dimensions. Larger representable shapes, duplicate Float64
atoms, and every possible NaN payload are not exhaustively tested. This
establishes neither a minimum basis nor whole-word/whole-language equivalence.
No performance or automatic-optimization claim is made. Broad repository
tests, demo and package-smoke were skipped: only new trial files were added,
with no core/config/task changes.
