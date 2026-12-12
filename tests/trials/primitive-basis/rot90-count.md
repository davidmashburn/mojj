# Rank-two rotation by a caller-supplied count

This trial covers [derivation-backlog row 10](derivation-backlog.md). The candidate takes a **scalar signed Int64 quarter-turn
count on the left** and a **valid dense rank-two Bool, Int64 or Float64 noun on
the right**. Positive counts turn counterclockwise; negative counts turn
clockwise. The count is not a literal baked into an expression.

## Authored phrase

```text
signs is ((iota 2) bind gather) of (rotate bind 1 1 _1 _1) of left
indexGrid is ((rotate bind (iota 2)) of left) transpose (iota of (signs times (shape of right)))
rot90Count is indexGrid gather (ravel of right)
```

Read it as: select two cyclic signs, build signed shape indices, put their axes
in turn order, and gather the source atoms. For a count `k`, rotating
`1 1 _1 _1` and selecting its first two entries gives:

| `k mod 4` | Shape signs | Output axes |
| --- | --- | --- |
| 0 | `1 1` | `0 1` |
| 1 | `1 _1` | `1 0` |
| 2 | `_1 _1` | `0 1` |
| 3 | `_1 1` | `1 0` |

Signed `iota` reverses the selected coordinates while retaining positive
dimensions. The axis order is itself `k rotate iota 2`. The index grid therefore
already has the output shape, including swapped empty dimensions. Gathering
from the ravel retains the grid's dimensions, so no final `reshape` is needed.
Only the index grid is transposed; the source's data atoms never participate in
arithmetic.

There is **no explicit `abs k`, `-k`, `k + constant`, division through Float64,
host index tensor, host-selected expression, or runtime repetition**. Existing
`rotate` reduces its count with integer remainder on the nonempty control
vectors (lengths four and two), then adjusts a negative remainder. Its only
possible addition to that remainder is bounded by the small vector length.
Both `Int.MIN` and `Int.MAX` are safe. Multiplying nonnegative shape dimensions
by signs cannot produce `Int.MIN`: the most negative possible extent is
`-Int.MAX`. All control and index nouns are Int64.

The three names are actual CLI **verb aliases**. Literal operands need explicit
`bind`/`of` wiring to remain verbs. The companion's constants are their exact
CLI expansions, audited by [rot90-count.py](rot90-count.py). Every native
candidate call evaluates the same `Expr[ROT90_COUNT].dyad(Noun(k), source)`.
The host supplies only the two inputs.

## Leaves and allocations

Under [the counting rules](../../../docs/PRIMITIVE-BASIS-COUNTING.md), the
candidate has a **ten-leaf upper bound for this rank-two fragment**:

| Billed meaning | Role |
| --- | --- |
| dyadic `rotate` | Normalize the count implicitly on two cyclic control vectors |
| dyadic `gather` | Select two signs and gather source atoms |
| monadic `shape` | Observe the source dimensions |
| dyadic `times` | Apply the coordinate signs |
| monadic `iota` | Build Int64 `0 1` controls and the shaped source-flat index grid |
| dyadic `transpose` | Exchange the index axes for odd turns |
| monadic `ravel` | Present source atoms to the final gather |
| Int64 literals `2`, `1`, `_1` | Axis length and cyclic sign data (three leaves) |

Repeated meanings and literal occurrences bill once. `bind`, `of`, `left`,
`right`, grouping and alias expansion are free wiring. Fixture construction,
oracle arithmetic and assertions are excluded. `iota` and `transpose` remain
dependencies; this is not their elimination, a minimum-basis proof, or a
whole-word NumPy API bound. `iota 2` avoids a subtle extra literal leaf: a bare
`0 1` noun is Bool, whereas the `1` in `1 1 _1 _1` is Int64. Billing literals
by both value and dtype would make that bare-vector version eleven leaves.

For `N` source atoms, `iota` materializes **N Int64 indices**; transposing that
grid produces another N-element index noun (even an identity transpose copies
it). `ravel` copies the source's active storage under current owned-Noun
semantics; the final gather allocates the N-atom result. Short rotations,
sign selection, shape multiplication, dimensions, alias literals and expression
wiring add small nouns and potentially further value copies. Those are not
elided by naming an alias. No exact peak-allocation count, allocator trace,
view semantics, automatic optimization or performance benefit is claimed.
Even zero/full-turn counts build a map and a fresh result. NumPy view/stride
behavior is outside the dense-value claim.

Nonempty shapes need `N <= Int.MAX // 8` for the Int64 index buffer, plus enough
memory for all intermediates. This can constrain Bool data more than its own
storage would. Resource exhaustion is untested. Empty shapes need no atom
buffer or coordinate division, and the replay exercises huge metadata extents
in both axis positions without allocating those extents.

## Focused verification

The independent oracle uses output-to-input coordinates. For source shape
`h,w`, output coordinate `r,c` selects input coordinates:

| Normalized count | Input coordinate |
| --- | --- |
| 0 | `r,c` |
| 1 | `c,w-1-r` |
| 2 | `h-1-r,w-1-c` |
| 3 | `h-1-c,r` |

The oracle never calls rotate, signed iota, transpose, gather or any NumPy
implementation. Its four coordinate cases build only expectations after the
one candidate has run; they never select or feed a candidate expression.

Reproduce from the checkout root:

```sh
PYTHONDONTWRITEBYTECODE=1 python3 tests/trials/primitive-basis/rot90-count.py
DERIVED_CHECK=1 PYTHONDONTWRITEBYTECODE=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/rot90-count.mojj
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/rot90-count.mojo
git diff --check
```

Verified on **2026-12-11 (America/New_York)** against checkout base
`1adc5047b97f7d3d547b20d4e7492f8bde7006e0` plus the four files below, using the
pinned **Mojo 1.1.0 (`8189361e`)**. The alias audit and final compiled replay
exited **0**. The expanded dyadic body uses **33 syntax nodes**, below the
parser's 64-node limit.

The native replay printed:

```text
One parsed dyadic body; syntax nodes: 33
Outside-domain controls: 4 admitted, 5 rejected (not a strict Int64/rank guard)
Verified 76 shapes x 3 dtypes x 77 signed Int64 counts: 17556
Empty comparisons: 5313 ; even turns: 9348 ; odd turns: 8208
Also 17556 inverse rotations and unchanged-input checks; 77 exact Int64 controls/maps
Input nouns: 228 ; input atoms: 3114 ; exact dtype/shape/storage and Float64 bits, including NaN payloads
```

- **76 shapes:** all 64 rank-two shapes with each extent in `0..7`; four
  additional rectangles `2x17`, `17x2`, `3x31`, `31x3`; eight metadata-only
  empties with nonzero extent `2^53`, `2^53+1`, `2^60`, or `Int.MAX` in either
  axis position. The grid includes squares, both rectangle orientations,
  singleton axes, `0x0`, and both zero-axis positions.
- **77 distinct signed counts:** every integer in `-12..12`, the first eight
  Int64 values starting at `Int.MIN`, the last eight ending at `Int.MAX`, and
  offsets `-4..4` around both signs of `2^53` and `2^62`. All four residues
  occur at both extrema and beyond Float64's consecutive-integer range.
- **228 source nouns / 3,114 input atoms:** all three dtypes per shape. The
  Int64 patterns include extrema and both signs of `2^53+1`; the Float64
  patterns include both zeros, both infinities, signed quiet NaN payloads,
  a signalling NaN payload, both signs of the least subnormal, and ordinary
  values. Fixture construction itself is checked against the intended bits.
- **17,556 output comparisons:** exact dtype, rank, dimensions, length,
  active/inactive storage lengths and ordered atom bits. The coordinate
  oracle and Float64 assertions read raw buffers, independently of the
  candidate's atom-selection path. **5,313** comparisons have typed empty
  results. There are also **17,556** inverse rotations and unchanged-input
  checks, plus **77** independent sign/order/index-grid checks.

The compiler emitted two `unreachable code after compile-time assertion
failure` warnings at `src/mojj/strings.mojo:424` and `:427`; the final run
reported no compile or runtime error.

The scoped real CLI run also exited **0** and printed:

```text
derived check: 14 block(s), 43 compared result(s) match
```

Those blocks exercise the three authored aliases, both rectangle orientations,
all four turn residues, positive and negative counts, Int64 extrema and nearby
values, counts beyond `2^53`, singleton axes, signed Float64 zero, Bool data,
and typed empty shapes. `turnCount` is a caller noun binding, including
`Int.MIN` and `Int.MAX`, rather than a baked-in alias literal. CLI comparisons
use displayed values; dtype/storage/Float64-bit checks come from the compiled
replay above.

## Domain differences and limits

No value, dtype, shape or Float64-bit mismatch was observed in the measured
rank-two domain. This is a sampled atom/count/shape sweep plus the coordinate
argument above, not enumeration of every representable noun.

The phrase has **no strict scalar-Int64 or rank-two admission guard**. In the
compiled outside-domain controls it accepts Float64 `1.0`, Bool `True`, and a
one-entry Int64 count vector `[1]` as one turn; an empty Int64 count vector
acts as zero turns. Float64 `1.5` rejects with
`rotate requires an integer within Int64 range`; a two-entry count vector
rejects with `rotate count has too many axes`. The tested scalar, vector and
rank-three source nouns also reject. These nine controls describe the measured
body, not complete validation or diagnostic equivalence with NumPy.

There is no public Mojj `rot90` target. No NumPy package was used: the reference
is the independent coordinate oracle, so no claim is made about NumPy's input
coercion, other axes/ranks, unusual controls, metadata admission, views,
strides or exception messages. Malformed nouns, nonfinite Float64 controls,
nonempty allocation boundaries, exact peak memory, allocation failure and
performance were not tested. Broad `test`, `demo`, `package-smoke`, indexing
sweeps and the unscoped trial suite were deliberately skipped.

## Manifest and cleanup

The trial consists of four files:

| File | Purpose |
| --- | --- |
| [rot90-count.mojj](rot90-count.mojj) | Actual authored aliases and CLI fixtures |
| [rot90-count.mojo](rot90-count.mojo) | One compiled candidate, coordinate oracle and typed sweep |
| [rot90-count.py](rot90-count.py) | Exact alias-expansion parity and lexical leaf audit |
| [rot90-count.md](rot90-count.md) | Phrase, counting, allocations, evidence and limits |
