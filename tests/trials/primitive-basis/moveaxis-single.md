# Move one signed axis, with runtime rank

[The authored verb](moveaxis-single.mojj) takes an **Int64 vector
`[source, destination]`** on the left and a dense owned Bool, Int64, or Float64
noun on the right. It moves the selected axis to the destination and preserves
every other axis in order. One body handles rank and controls as data, with no
host-selected verb or supplied permutation. This addresses the single-axis
fragment of row 7 of [the backlog](derivation-backlog.md); multiple simultaneous
moves remain outside this trial.

The construction fits the existing parser: its expanded body has **59 syntax
nodes**, below the current 64-node limit. This extends the prior
[rank-two move](moveaxis-rank2.mojj)
and reuses the runtime axis-list idea from [single-axis flip](flip-single-axis.md).

## Read the phrase

```text
axes          is iota of shape of shape of right
withoutSource is ((head of left) take right) append ((increment of head of left) drop right)
insertAt      is ((tail of left) take right) append ((head of left) append ((tail of left) drop right))
axisOrder     is left insertAt withoutSource
moveAxis      is ((left gather axes) axisOrder axes) transpose right
```

`axes` observes the noun's rank and constructs `[0, ..., rank-1]`. Gathering
the **whole pair** from that vector validates and normalizes both signed axes.
For the helpers `axisOrder`, `withoutSource` and `insertAt`, the left argument
is this normalized pair and the right argument is an axis vector. `head`
selects the source, and `tail` selects the destination (the pair's last item).

`withoutSource` appends the axes before the source to the axes after it.
`insertAt` appends the first `destination` remaining axes, the source axis,
and the rest. The fork `left insertAt withoutSource` passes the original pair
and the shortened list to `insertAt`. Normalization therefore occurs once
before these helpers. The final dyadic `transpose` consumes a complete output
axis order. No data atom participates in the control arithmetic.

For rank four, `[0, 2]` yields `[1, 2, 0, 3]`, while `[2, 0]` yields
`[2, 0, 1, 3]`. Moving an axis to itself gives the identity order. At rank one,
removal produces an empty Int64 vector and insertion restores `[0]`. Empty
data needs no candidate branch: its dimensions are permuted and dtype retained.

The definitions are **verb aliases**, expanded by the CLI, rather than staged
noun assignments. The companion's `MOVE` constant is the exact expansion of
`moveAxis`. Every native case evaluates `Expr[MOVE].dyad(pair, source)`, and
the CLI fixtures call the actual aliases. The native controls are separately
checked for Int64 storage, dimensions, normalized values and axis order.

## Leaves and dependencies

Under [the counting rules](../../../docs/PRIMITIVE-BASIS-COUNTING.md), this is a
**ten-leaf upper bound for the measured single-axis fragment**:

| Billed meaning | Role |
| --- | --- |
| monadic `shape` | Observe shape and rank |
| monadic `iota` | Construct the axis list |
| dyadic `gather` | Validate and normalize the signed pair |
| monadic `head` | Select the source axis |
| monadic `tail` | Select the destination axis |
| monadic `increment` | Locate the first axis after the source |
| dyadic `take` | Select prefixes |
| dyadic `drop` | Select suffixes |
| dyadic `append` | Remove and insert while retaining order |
| dyadic `transpose` | Apply the derived full axis order |

Repeated meanings bill once. All candidate helpers are expanded; binding,
application, grouping, `of`, `left`, `right` and fork wiring are free. There
are **no candidate literals**. Fixture construction, typed references and host
assertions are excluded. `transpose` remains a dependency. This is neither a
gather-only elimination of transpose, a minimum-basis proof, nor a bound for
the full axis-list API of `numpy_moveaxis`. No performance claim is made.

## Focused verification

Verified on 2026-12-11 against checkout base
`363b0d32b3e094629bb0992f7e14ecdd5e62fea2` plus these three trial files, using
the pinned **Mojo 1.1.0 (`8189361e`)**.

The [native replay](moveaxis-single.mojo) exited **0**:

```text
Parsed one dyadic body; syntax nodes: 59
Confirmed two shape-admission differences outside the grid
Verified: 340 shapes x 3 dtypes; 56880 signed-pair cases against two oracles; 37944 empty cases
Also: 56880 inverse moves; 8235 paired invalid-control rejections
Input atoms: 4662 ; exact dtype/shape/storage and Float64 bits; source inputs unchanged
```

The grid contains every shape of ranks **1–4** with every extent in **`0..3`**:
340 shapes, including 220 empty shapes, 90 nonempty shapes containing a
singleton, and 30 shapes with all extents in `2..3`. For each of three dtypes
and every `source, destination` in `[-rank, rank)`, it checks:

- **1,020 input nouns containing 4,662 atoms**, with **56,880 signed-pair
  cases**. These partition into **15,024 identities**, **20,928 moves toward
  a higher axis position**, and **20,928 moves toward a lower position**.
  All four sign representations of each normalized pair are covered.
- The actual parsed body against both typed `numpy_moveaxis(source, s, d)`
  and an independent coordinate oracle. The latter uses an interval formula
  for the axis order, decodes each output flat index, and independently
  re-encodes the input coordinates. It calls neither `transpose` nor a NumPy
  permutation implementation. This matters because the typed export and
  phrase transpose share the production permutation kernel.
- Exact dtype, rank, dimensions, length, storage-buffer lengths, ordered
  Int64/Bool atoms and **UInt64 Float64 bits**, including NaN payloads. The
  integer fixtures contain `Int.MIN`, `Int.MAX` and both signs of `2^53+1`;
  float fixtures contain both zeros, infinities, signed quiet NaN payloads,
  a signalling NaN payload, the least positive subnormal and ordinary values.
- **37,944 typed-empty cases**, including non-leading zero extents; varied
  multi-atom trailing cells; **56,880 inverse moves**; unchanged source inputs.
- Each array rejects `rank`, `-rank-1`, `Int.MIN` and `Int.MAX` in either
  control position, with the other position zero: **8,160 paired rejections**.
  Three scalar nouns reject the Cartesian product of `0, -1, 1, Int.MIN,
  Int.MAX`: **75 more**, totaling **8,235**. Scalars have no valid explicit
  single-axis move. Error outcomes match; diagnostic text does not: the
  candidate reports `gather index out of range`, the typed reference reports
  `numpy axis out of range`.

Counts describe fixtures and control cases, not exhaustive atom values. Native
replay emitted two existing `unreachable code after compile-time assertion
failure` warnings from `src/mojj/strings.mojo:413` and `:416`; assertions passed.

The CLI trial exited **0**:

```text
derived check: 14 block(s), 44 compared result(s) match
```

It has **14 source blocks and 44 displayed results**. It includes
both directions, identities, equivalent signed controls, all three dtypes,
empty and singleton axes, and ranks 1–4. References are phrase-callable
transpose or the unchanged noun; typed `numpy_moveaxis` is not phrase-callable.
CLI display matching establishes neither storage dtype nor Float64 bit equality;
those are covered by the native replay. Some CLI extents (4 and 5) exceed the
native grid and have only this display evidence.

## Reproduce

With this checkout's Pixi environment installed, run only these trials:

```sh
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/moveaxis-single.mojj
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/moveaxis-single.mojo
```

The alias-expansion and lexical leaf census can be repeated from the root:

```sh
python3 - <<'PY'
import re, sys
from pathlib import Path
sys.path.insert(0, 'bin')
from mojj_prompt import expand_verbs
p = Path('tests/trials/primitive-basis')
verbs = {}
for line in (p / 'moveaxis-single.mojj').read_text().splitlines():
    if not line.strip(): break
    name, body = line.split(' is ', 1)
    verbs[name] = expand_verbs(body, verbs)
constants = dict(re.findall(r'^comptime (\w+) = "([^"]+)"$', (p / 'moveaxis-single.mojo').read_text(), re.M))
for constant, alias in [('AXES', 'axes'), ('ORDER', 'axisOrder'), ('MOVE', 'moveAxis')]:
    assert constants[constant] == verbs[alias]
assert constants['NORMALIZED'] == expand_verbs('left gather axes', verbs)
leaves = set(re.findall(r'[A-Za-z_]+', verbs['moveAxis'])) - {'left', 'right', 'of'}
assert leaves == {'shape', 'iota', 'gather', 'head', 'tail', 'increment', 'take', 'drop', 'append', 'transpose'}
print('Exact alias parity; billed meanings:', len(leaves))
PY
```

## Limits and admission differences

Two direct probes deliberately lie **outside** the equivalence grid:

1. The phrase moves Float64 empty shape `[0, 2^60]` to `[2^60, 0]` for pair
   `[0, 1]`. The typed oracle rejects the input with `shape byte count overflows
   Int` because its nonzero extents exceed the byte-count limit.
2. The phrase accepts an Int64 noun with **65 singleton axes**, moves axis 0
   to 64, and emits the expected complete axis order. The typed oracle rejects
   it with `supports at most 64 dimensions`.

Consequently this is **not whole-domain equivalence** with the typed export.
Other shapes/ranks, arbitrary atom values, malformed nouns, non-pair or
non-Int64 controls, simultaneous axis lists, views, other resource boundaries
and performance remain unverified. Broad indexing sweeps, `pixi run test`,
`pixi run demo` and `pixi run package-smoke` were skipped: this is a focused
trial with no core changes. Scratch tools/logs and task-created empty
environment metadata were removed after retaining the commands and results here.
