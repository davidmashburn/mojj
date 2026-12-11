# One signed-axis flip, with runtime rank

[The authored dyadic verb](flip-single-axis.mojj) accepts a scalar Int64 axis
on the left and a dense owned Bool, Int64, or Float64 noun on the right. The
six-leaf equivalence claim covers ranks 1–4 with each extent in `0..4`. One
body handles the rank and axis as data; the host supplies neither a selected
verb nor a permutation/index map. This advances row 9 of
[derivation-backlog.md](derivation-backlog.md) beyond `reverse rank 2`'s fixed
rank-three middle axis.

Implementation reference: `9de33a0446630fe29bb02c286637ffdf4bf3225e` plus these
three new files. The locally available `origin/project-planning` reference at
`9d6b4c2195e03658f46d4a76bfb031f87573c15d`, `plans/primitive-basis.md`, was
inspected without fetching or modifying it.

## Read the phrase

```text
axes      is iota of shape of shape of right
selected  is left gather axes
toFront   is selected rotate axes
fromFront is reverse of (selected rotate (reverse of axes))
flipAxis  is fromFront transpose (reverse of (toFront transpose right))
```

For rank `r`, the shape of the shape vector is `[r]`; `iota` accepts that
one-axis shape and produces the Int64 vector `[0, ..., r-1]`. Gathering a scalar
signed axis from that vector both normalizes it and checks its range. If the
normalized axis is `a`, `toFront` is the full permutation obtained by rotating
the axis list left by `a`; `fromFront` rotates it right by `a`. Reversing a
vector, rotating left, then reversing again gives the inverse rotation:
`reverse (a rotate reverse axes) = (-a) rotate axes`. This reuses the same
monadic `reverse` that flips the data. Dyadic `transpose` consumes these as
complete output-axis orders. Monadic `reverse`
then reverses the leading axis of the transposed noun, carrying every trailing
cell intact. The inverse transpose restores the original shape and axis order.

For shape `2 3 4 2`, axis `2` or `_2` selects `a = 2` and gives orders
`2 3 0 1` and `2 3 0 1`. For axis `1` or `_3`, they are `1 2 3 0` and
`3 0 1 2`, so the construction also exercises distinct forward and inverse
orders. In either case only source coordinate `a` is mirrored. For rank one,
both orders are `[0]`. A singleton axis is an identity. Empty extents retain
their positions after the inverse permutation, with their original storage
dtype; they need no exceptional candidate path.

These are **verb bindings**, not staged host computations. The CLI expands
them to one phrase. The native companion's `FLIP` constant is the exact CLI
alias expansion, evaluated with `Expr[FLIP].dyad(Noun(axis), source)` for every
case. The four helpers and `flipAxis` are unchanged across ranks and controls.
The expanded body parses as one verb with **50 syntax nodes**, below the
current parser's limit of 64.

## Counting and assumptions

Under [the counting rules](../../../docs/PRIMITIVE-BASIS-COUNTING.md), the
construction has a **six-leaf upper bound for this single-axis fragment**:

| Billed meaning | Role |
| --- | --- |
| monadic `shape` | Observe extents, then the shape vector's length |
| monadic `iota` | Construct the axis list |
| dyadic `gather` | Validate and normalize the supplied signed axis |
| dyadic `rotate` | Construct the forward and inverse axis orders |
| dyadic `transpose` | Move the selected axis to the front and restore order |
| monadic `reverse` | Construct the inverse rotation and reverse the selected axis |

Repeated meanings bill once. Naming, grouping, application, `of`, `left`, and
`right` are free wiring. There are no candidate literals or modifiers beyond
free wiring. Fixture construction, references and assertions are excluded.
`transpose` and `reverse` remain dependencies; this is not a gather-only
elimination of them, a minimum-basis proof, or a performance claim. Reshape
and coordinate arithmetic are unnecessary for this construction.

Shape, rank, selected axis and permutation controls remain Int64, including
for Bool/Float64 data and typed empties. The replay checks those control
dtypes and their actual values. No source atom is converted to an index. The
integer fixtures include `Int.MIN`, `Int.MAX`, and both signs of `2^53 + 1`;
the Float64 fixtures include both zeros, infinities, signed quiet NaN payloads,
a signalling NaN payload and the least positive subnormal. Order is checked
against the independent typed `numpy_flip` implementation, not another
transpose/reverse expression.

The `rank` conjunction does reject a computed operand. The native replay
actually parses both `reverse rank (tally of shape)` and the session-style
`reverse rank cellRank` (`session=True`); both fail with the rank-literal
requirement. Here the runtime rank lives in a noun axis list, so that restriction
does not require fixed-rank dispatch or a grammar/core change.

An arithmetic probe also evaluates the Int64 noun `9007199254740993`, then
`9007199254740993 divide 1` and `floor (9007199254740993 divide 1)`. Division
rounds the value to Float64 `9007199254740992`; floor returns **Int64**
`9007199254740992`, having already lost the bit. An integer result dtype does
not establish exact integer index arithmetic. This phrase avoids that path
entirely; the scalar probe does not claim a practical allocation of `2^53`
atoms or prove equivalence at resource limits.

## Focused verification

Run from the repository root with the pinned Mojo 1.1.0 toolchain:

```sh
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/flip-single-axis.mojj
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/flip-single-axis.mojo
```

The final six-meaning native replay on 2026-12-11 exited **0**:

```text
Parsed one dyadic body; syntax nodes: 50
Integer probe: 9007199254740993 ; floor after Float64 divide: 9007199254740992
Verified: 780 shapes x 3 dtypes; 17580 signed-axis oracle comparisons; 10068 empty comparisons
Also: 17580 involutions; 9375 paired invalid-axis rejections; 3 monadic scalar identities
Input atoms: 33330 ; exact dtype/shape/storage and Float64 bits; source inputs unchanged
```

Mojo also emitted four `unreachable code after compile-time assertion failure`
warnings in existing `src/mojj/strings.mojo` at lines 413, 416, 424 and 427;
the replay ran and every assertion passed. Those core files were not changed.
A lexical census separately confirmed exact CLI/native expansion parity for
the five definitions, six distinct billed meanings, and the coverage totals.

The CLI trial has **11 source blocks and 33 displayed results**. Each block
compares a positive and an equivalent negative axis with a phrase-callable
reference, an explicit expected noun, or the unchanged singleton/empty noun.
It includes ranks 1–4, all three storage types, and singleton/zero extents.
CLI display matching alone does not verify storage dtype or Float64 bits.

The final six-meaning CLI replay on 2026-12-11 also exited **0**:

```text
derived check: 11 block(s), 33 compared result(s) match
```

The [native replay](flip-single-axis.mojo) covers all **780 shapes** of ranks
1–4 with every extent in `0..4`, including **120 shapes with all extents in
`2..4`**, 220 nonempty shapes containing a singleton, and 440 empty shapes.
For each of three dtypes it tests every axis in `[-rank, rank)`, comparing
the actual parsed candidate with typed `numpy_flip(source, axis)`:

- **2,340 input nouns; 17,580 signed-axis oracle comparisons**, including
  **10,068 typed-empty comparisons**. Input fixtures contain 33,330 atoms.
- Exact dtype, rank, dimensions, length, storage-buffer lengths, and ordered
  atoms; Float64 atoms compare by UInt64 bits, including NaN payloads.
- **17,580 additional involution checks** and unchanged source inputs.
- Each array also tests `rank`, `-rank-1`, `Int.MIN`, and `Int.MAX`. Both the
  candidate and oracle raise, including with zero data atoms.
- Three scalar nouns (Int64, Float64 and Bool) test axes `0`, `-1`, `1`,
  `Int.MIN`, and `Int.MAX`: both reject every explicit axis. This yields
  **9,375 paired invalid-axis rejections** in total. Monadic native
  `numpy_flip` separately preserves each scalar, as expected.

The candidate reports `gather index out of range` for these invalid controls;
the oracle reports `numpy axis out of range`. Success/error outcomes match;
diagnostic text does not. Outside the advertised Int64-scalar-axis domain,
the candidate accepts Float64 `1.0` and Bool true as axis 1, rejects fractional
`0.5`, and rejects the huge Int64 axis `9007199254740993`; these are direct
probes of numeric gather controls, not an extension of the typed oracle's
axis contract.

The shape checks differ outside the measured grid. For axis zero the phrase
can return a Float64 array of shape `[0, 2^60]` with zero atoms, or an Int64
array with 65 singleton axes. The typed oracle rejects the former because the
nonzero extents exceed its byte-count limit and the latter because it accepts
at most 64 dimensions. Both cases are in the native replay.

The experiment covers one explicit axis. Monadic all-axis flip, axis lists,
malformed nouns, views, other resource boundaries and performance remain open.
The focused runs exercised the native phrase and CLI. Broad core gates were skipped.
