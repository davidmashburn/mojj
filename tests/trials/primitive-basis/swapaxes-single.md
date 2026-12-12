# Swap two signed axes, with runtime rank

[The authored dyadic verb](swapaxes-single.mojj) takes a two-item Int64 vector
`[a, b]` on the left and a dense owned Bool, Int64, or Float64 noun on the
right. It swaps those axes, retaining every other axis in place. Rank and both
controls are data; the host supplies neither an axis order nor a selected verb.
This addresses the rank-generic pair-construction portion of row 6 in
[the backlog](derivation-backlog.md). It retains ordinary dyadic `transpose`;
it does not implement a new transpose kernel or the separate full-permutation
validator.

## Read the phrase

```text
axes      is iota of shape of shape of right
distance  is tail minus head
direction is ((head of left) equal right) minus ((tail of left) equal right)
axisOrder is right plus ((distance of left) times direction)
swapAxes  is ((left gather axes) axisOrder axes) transpose right
```

`axes` produces `[0, ..., rank-1]`. Gathering the **whole signed pair** from
that vector validates and normalizes both indices before any subtraction.
The helpers then receive the normalized pair on the left and the axis vector
on the right. `distance` is the signed difference `b-a`; `direction` is `+1`
at axis `a`, `-1` at axis `b`, and zero elsewhere. Thus `axisOrder` adds `b-a`
at `a` and subtracts it at `b`. When `a=b`, both difference and direction are
zero, giving the identity. For example, pair `[0, 2]` at rank four gives
`[2, 1, 0, 3]`, preserving the intervening axis rather than moving it.

The final `transpose` receives this complete order and the original noun.
No data atom enters control arithmetic. Empty and singleton extents require
no candidate branch; their shape and storage dtype follow the permutation.
Scalars have no valid explicit axis, including for an equal pair.

These are **verb aliases**, expanded by the normal CLI, not staged noun
assignments. The [compiled replay](swapaxes-single.mojo) uses the exact
expansion in `Expr[SWAP].dyad(pair, source)` on every case. It also checks the
axis vector, normalized pair and derived order for Int64 dtype, dimensions and
values. The same body parses as one verb with **47 syntax nodes**, within the
current 64-node limit.

## Leaves and aliases

Under [the counting rules](../../../docs/PRIMITIVE-BASIS-COUNTING.md), this is
a **ten-leaf upper bound for the measured two-axis fragment**:

| Billed meaning | Role |
| --- | --- |
| monadic `shape` | Observe shape, then rank |
| monadic `iota` | Construct the axis vector |
| dyadic `gather` | Validate and normalize the signed pair |
| monadic `head` | Select the first normalized axis |
| monadic `tail` | Select the last normalized axis |
| dyadic `minus` | Compute the signed distance and direction |
| dyadic `equal` | Locate the two axes |
| dyadic `times` | Scale the direction by the distance |
| dyadic `plus` | Construct the swapped order |
| dyadic `transpose` | Apply that order to the data noun |

All helper aliases are expanded, repeated meanings bill once, and there are
**no candidate literals**. Binding, grouping, application, `of`, forks, `left`
and `right` are free wiring. Fixture generation, oracles and assertions are
excluded. `transpose` remains a dependency. This is neither a minimum-basis
proof, an elimination of transpose, nor a performance claim.

The signed-normalization construction reuses [single-axis move](moveaxis-single.md)
and [single-axis flip](flip-single-axis.md). The fixed-rank
[swap](swapaxes-rank3.mojj) and [axis-list transpose](transpose-axis-list-rank3.md)
trials provide preceding witnesses; this trial constructs only a pair swap.

## Focused verification

Verified on 2026-12-11 against base
`0e07e67a0eb4c438c80e8723571748f771f997be` plus these three trial files,
using pinned **Mojo 1.1.0 (`8189361e`)**. The native replay exits **0**:

```text
Parsed one dyadic body; syntax nodes: 47
Shape admission: 6 byte-ceiling empty cases match; 2 differences outside the grid
Control admission outside pair contract: 6 accepted forms; 5 rejected forms
Verified: 348 shapes x 3 dtypes; 158184 signed-pair cases against two oracles; 88596 empty cases
Also: 158184 involutions; 12603 paired invalid-control rejections
Input atoms: 4806 ; exact dtype/shape/storage and Float64 bits; source inputs unchanged
```

The grid includes every shape of ranks **1–4**, with every extent in **`0..3`**
(340 shapes). At each of ranks **5, 6, 8 and 64**, it adds two sparse shapes:
all extents start at one, then axes `0`, `rank//2`, and `rank-1` become `2, 3, 2`;
one copy also sets axis `rank//3` to zero. Each higher-rank nonempty fixture has
only 12 atoms. In total: **348 shapes, 1,044 input nouns, 4,806 input atoms**.

For each shape and dtype, the replay tests every pair in `[-rank, rank)^2`:

- **158,184 cases**, including all four sign representations of each normalized
  pair: **17,016 equal-axis identities** and **141,168 distinct-axis swaps**.
- The compiled phrase against real typed `numpy_swapaxes(source, a, b)` and
  an independent coordinate oracle. The typed export and phrase transpose share
  the production permutation kernel, so typed agreement alone is insufficient.
  The independent model substitutes axes with branches, decodes each output flat
  index and re-encodes source coordinates; it calls no permutation kernel and
  uses none of the candidate's comparison-mask arithmetic.
- Exact dtype, rank, dimensions, length, active/inactive storage-buffer lengths,
  ordered Int64/Bool atoms, and **UInt64 Float64 bits**, including NaN payloads.
  Fixtures include `Int.MIN`, `Int.MAX`, both signs of `2^53+1`, both floating
  zeros, infinities, signed quiet NaNs, a signalling NaN and a subnormal.
- **88,596 typed-empty cases**, including non-leading zero extents; swaps with
  multi-atom trailing cells; **158,184 double-swap identities**; unchanged inputs.
- Every array rejects `rank`, `-rank-1`, `Int.MIN` and `Int.MAX` in either
  position with the other zero, and with both positions invalid and equal:
  **12,528 paired rejections**. Three scalar dtypes reject the Cartesian product
  of `0, -1, 1, Int.MIN, Int.MAX`: **75 more**, totaling **12,603**. Outcomes
  match; diagnostics differ: `gather index out of range` versus
  `numpy axis out of range`.

These are bounded shape/control sweeps with representative atoms, not exhaustive
atom values. Compilation emits two existing `unreachable code after compile-time
assertion failure` warnings at `src/mojj/strings.mojo:424` and `:427`.

The ordinary CLI trial exits **0** with **16 source blocks / 51 displayed
results**. It covers signed and equal controls, both pair orders, all three
dtypes, ranks 1–5, empty axes and trailing cells. Display equality alone does
not verify dtype or floating bits; the native replay supplies that evidence.

```text
derived check: 16 block(s), 51 compared result(s) match
```

An additional normal-CLI failure replay exits **1**, as expected, with four
`gather index out of range` errors and one
`gather requires an integer within Int64 range` error. It covers invalid first,
second and equal controls on empty Float64 data, a scalar noun, and a fractional
control. Its exact input is reproduced below.

## Admission and limits

The native admission probes are separate from the grid totals:

- Both implementations accept empty shapes `[0, Int.MAX//8]` for Int64/Float64
  and `[0, Int.MAX]` for Bool, as well as the reversed shapes: **six cases at
  the nonzero-extent byte ceiling**. Rank 64 is also inside the grid.
- For Float64 empty `[0, 2^60]`, the phrase produces `[2^60, 0]`, while the
  typed export rejects the input with `shape byte count overflows Int`.
- For 65 singleton axes, the phrase constructs the correct complete order for
  `[0, 64]` and returns the singleton noun; the typed export rejects it with
  `supports at most 64 dimensions`.
- This is **not a control cardinality/dtype validator**. On an Int64 matrix,
  scalar `0`, an empty Int64 vector and `[1]` all give identity; `[0, 0, 1]`
  swaps the first and last selected axes. Float64 `[0.0, 1.0]` and Bool
  `[False, True]` also swap them. `[0, 2, 1]` is rejected at rank two despite
  its invalid middle item being unused by `head`/`tail`. Float64 pairs with
  first item `0.5`, NaN, positive infinity or negative infinity are rejected.
  These **six accepted and five rejected forms** are observations outside the
  two-item Int64 contract, not equivalence checks against a typed pair API.

Consequently this is **not whole-domain equivalence** with the typed export.
Other shapes/ranks, arbitrary atom values, malformed nouns, other control forms,
views, allocation/resource failures and performance remain unverified.
Verification covered the scoped native and CLI trials. Full project, demo, and
package suites were skipped for this trial-only change.

## Reproduce

With this checkout's Pixi environment installed:

```sh
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/swapaxes-single.mojj
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/swapaxes-single.mojo
```

Normal-CLI failure replay (expected exit **1** and five errors):

```sh
{
  sed -n '1,5p' tests/trials/primitive-basis/swapaxes-single.mojj
  cat <<'MOJJ'
source is 2 0 3 reshape 0.5
3 0 swapAxes source
0 _4 swapAxes source
3 3 swapAxes source
0 0 swapAxes 1
0.5 1 swapAxes source
MOJJ
} | pixi run mojj run -
```

The alias parity and leaf census can be checked without compiling:

```sh
python3 - <<'PY'
import re, sys
from pathlib import Path
sys.path.insert(0, 'bin')
from mojj_prompt import expand_verbs
p = Path('tests/trials/primitive-basis')
verbs = {}
for line in (p / 'swapaxes-single.mojj').read_text().splitlines():
    if not line.strip(): break
    name, body = line.split(' is ', 1)
    verbs[name] = expand_verbs(body, verbs)
constants = dict(re.findall(r'^comptime (\w+) = "([^"]+)"$', (p / 'swapaxes-single.mojo').read_text(), re.M))
for constant, alias in [('AXES', 'axes'), ('ORDER', 'axisOrder'), ('SWAP', 'swapAxes')]:
    assert constants[constant] == verbs[alias]
assert constants['NORMALIZED'] == expand_verbs('left gather axes', verbs)
leaves = set(re.findall(r'[A-Za-z_]+', verbs['swapAxes'])) - {'left', 'right', 'of'}
assert leaves == {'shape', 'iota', 'gather', 'head', 'tail', 'minus', 'equal', 'plus', 'times', 'transpose'}
assert not re.search(r'\d', verbs['swapAxes'])
print('Exact alias parity; 10 billed meanings; no candidate literals.')
PY
```
