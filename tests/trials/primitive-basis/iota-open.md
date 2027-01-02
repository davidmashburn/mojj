# Monadic `iota` without the `iota` leaf

Companion note for [PRIMITIVE-BASIS.md](../../../docs/PRIMITIVE-BASIS.md). It records what Mojj’s native `i.` does, which derivation routes were tried, and whether monadic `iota` on a shape vector can be expressed without billing `iota` as a primitive.

**Inventory:** [`iota`](inventory.md#shape-and-construction) is `trial-linked` today because gather-index trials use `iota times insert outShape` for site grids ([README.md](README.md)). This note does not change that status; it separates *full native semantics* from *value-matched phrases on restricted inputs*.

## Native implementation

Monadic `iota` is implemented in [`_iota`](../../../src/mojj/arrays.mojo). It reads an integer **extent** noun (scalar or list; higher-rank controls are handled at list rank via `rank_monad`), builds magnitude shape axes, then fills row-major flat slots `0 … ∏extents − 1`, reversing coordinates on any **negative** extent (J-style; write `_3`, not `-3`, in Mojj sentences).

```mojo
def _iota(y: Noun) raises -> Noun:
    var extents = _control(y, "iota")
    var dims = List[Int]()
    for extent in extents:
        dims.append(_magnitude(extent))
    var size = _output_size(dims, NounDType.INT)
    var data = List[Int](length=size, fill=0)
    for flat in range(size):
        var remaining = flat
        var stride = 1
        var reversed = 0
        for axis in range(len(dims) - 1, -1, -1):
            var coord = remaining % dims[axis]
            remaining //= dims[axis]
            if extents[axis] < 0:
                coord = dims[axis] - 1 - coord
            reversed += stride * coord
            stride *= dims[axis]
        data[flat] = reversed
    return Noun(data).with_shape(dims)
```

Dyadic `iota` is documented as **unsupported** ([SYNTAX.md](../../../docs/SYNTAX.md)). Regression coverage lives in [`test_arrays.mojo`](../../test_arrays.mojo) (nonnegative and negative extents, empty extent list → scalar `0`, `iota 0` → empty vector, float near-int controls).

Surface syntax: `i.` / `iota` ([`_syntax.mojo`](../../../src/mojj/_syntax.mojo), [`bin/mojj_prompt.py`](../../../bin/mojj_prompt.py)).

## What kind of operation is `iota`?

Unlike gather-index trials, `iota` does **not** reindex an existing source noun. It **allocates** a fresh Int64 grid of consecutive indices shaped by the control. That places it outside shape-preserving unary closure (SPUC): the output values are not an atom-wise map of any input noun ([shape-lower-bound.md](shape-lower-bound.md)).

Gather-only constructions ([reindex.mojo](reindex.mojo), [transpose.mojj](transpose.mojj)) assume an index tensor is already available; the transpose leaf set still **keeps** `iota` for `sites is iota times insert outShape` because no shorter phrase without `iota` was found for watershed coordinates ([README.md](README.md)).

## Derivation attempts (evidence)

Commands below use `python3 bin/mojj run <file>` from the repo root (same harness as `pixi run test-primitive-basis-mojj`). [iota-witness.mojj](iota-witness.mojj) holds the checked-in phrases. Results labeled *spot check* come from scratch scripts run on 2026-12-08 and are not checked in.

### 1. Replication (`copy`) and literals

| Phrase | Result | Gap |
| --- | --- | --- |
| `3 copy 1` | `[True, True, True]` | Boolean replication, not Int64 `1` |
| `3 reshape 1` | `[True, True, True]` | Same dtype issue for integer scan input |
| `3 copy 0` | zeros as Boolean | No arithmetic progression |

Dyadic `copy` repeats **existing** atoms; it does not synthesize `0, 1, …, n−1` without a separate scan or lookup.

### 2. Reduction vs scan (`plus insert`, `plus prefix`)

| Phrase | Result | Gap |
| --- | --- | --- |
| `plus insert 3 reshape 1.0` | scalar `3.0` | Insert reduces; it is not an inclusive prefix sum |
| `plus prefix 3 reshape 1.0` | `shape [3, 3] [1.0, 0.0, 0.0, 1.0, 1.0, 0.0, 1.0, 1.0, 1.0]` | Monadic `plus prefix` lists the prefixes, padded with zeros; it does not sum them |
| `plus insert prefix 3 reshape increment 0` | `[1, 2, 3]` Int64 | J's `+/\` is an inclusive running sum, but it bills `prefix`, which is `native-only` in [inventory.md](inventory.md) |

The last two rows are spot checks. No J-core scan is checked in; [section 4](#4-avoiding-numpy.cumsum) applies `plus insert prefix` to `2 3`.

### 3. Partial phrase: inclusive prefix on ones (tested)

`numpy.cumsum` flattens its argument in row-major order and returns the running sums as a vector. Applied to ones shaped like the extent, it numbers the sites `1 … n` in row-major order. Decrementing gives `0 … n−1`, and reshaping to the extent restores the axes. The ones already have the extent's shape, so the phrase does not need the product `times insert ext`.

The result has the dtype of the ones. Literal `1` is Boolean, and `numpy.cumsum 3 reshape 1` raises `numpy kernels require Float64 nouns`. Literal `1.0` runs, but every result is Float64. `increment 0` is an Int64 one, so the scan, the decrement, and the reshape stay Int64.

The checked-in phrase for `i. 2 3`:

```text
ext is 2 3
ones is ext reshape increment 0
derived is ext reshape decrement numpy.cumsum ones
derived
i. ext
```

Both results print `shape [2, 3] [0, 1, 2, 3, 4, 5]`. Because the file ends with `derived` and its reference, `DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/iota-witness.mojj` compares those two lines and passes. The plain task already evaluates the file, since the runner globs every `*.mojj` here. On 2026-12-08 the plain and derived-check runs both passed and printed the same seven lines. Two earlier blocks in the file show the gaps. It opens with the Float64 phrase for scalar `3`, which prints `[0.0, 1.0, 2.0]` beside `[0, 1, 2]` from `iota 3`. A `2 _3` block then runs the same phrase on the magnitudes of a negative extent; [negative extents](#negative-extents) explains its three lines.

The `2 3` phrase bills five leaves: `reshape`, `increment`, `0`, `numpy.cumsum`, and `decrement`; the extent is a fixture. The Float64 phrase for `3` also bills five: `reshape`, `1.0`, `numpy.cumsum`, `minus`, and `1`. `numpy.cumsum` is **native-only** in [inventory.md](inventory.md); it is not part of the thirteen-leaf transpose basis.

**Results with Int64 ones (2026-12-08):**

| Target | Native `iota` | Cumsum phrase | Match | Evidence |
| --- | --- | --- | --- | --- |
| `i. 2 3` | `shape [2, 3] [0, 1, 2, 3, 4, 5]` | same line | exact | witness, derived check |
| `i. 3` | `[0, 1, 2]` | same line | exact | spot check |
| `i. 0` | empty Int64 vector | empty Int64 vector | exact | spot check |
| `i. 2 0` | `shape [2, 0] []`, Int64 | same | exact | spot check |
| empty extent list (`0 reshape 2`) | scalar `0` | scalar `0` | exact | spot check |
| `i. 2 _3`, `i. _3` | axes reversed | raises `shape axes must be nonnegative` | no | spot check; see [negative extents](#negative-extents) |

An empty result prints `[]` whatever its dtype, so the empty rows were checked by appending Boolean `1` (after `ravel` for `2 0`): Int64 empties print `[1]` and Float64 empties print `[1.0]`. With `1.0` ones the same phrases give Float64 `0.0 … 5.0` for `2 3`, an empty Float64 vector for `0`, and scalar `0.0` for the empty extent list. Do not use `match` to check dtype: it returns `True` when comparing the Float64 result for `2 3` with `i. 2 3`.

#### Negative extents

Native `iota` reverses each axis whose extent is negative. On 2-by-3, `i. _2 3` is `shape [2, 3] [3, 4, 5, 0, 1, 2]`, `i. 2 _3` is `shape [2, 3] [2, 1, 0, 5, 4, 3]`, and `i. _2 _3` is `shape [2, 3] [5, 4, 3, 2, 1, 0]`. `i. _3` is `[2, 1, 0]`.

The cumsum phrase does not reach these results. [iota-witness.mojj](iota-witness.mojj) checks points 2 and 3 for `2 _3`; the other cases are spot checks:

1. **It raises.** `ext reshape increment 0` fails with `shape axes must be nonnegative` for `2 _3` and `_3`, before the scan runs. Native `iota` succeeds on the same inputs, so under the [equivalence rule](../../../docs/PRIMITIVE-BASIS-COUNTING.md#equivalence) the phrase does not match on any domain that contains a negative extent.
2. **Magnitudes alone give wrong values.** Taking `abs` of the extent first lets the phrase run, but it returns the ascending values of the magnitude grid: `[0, 1, 2]` for `_3`, and `0 … 5` for `2 _3`. The error becomes a silent mismatch.
3. **The repair depends on the signs.** Let `asc` be the ascending grid built from the magnitudes. Mirroring it along the negative axes reproduces native output, but each sign pattern needs its own mirror:

| Extent | Mirror applied to `asc` | Result, identical to native | Evidence |
| --- | --- | --- | --- |
| `_2 3` | `reverse asc` | `shape [2, 3] [3, 4, 5, 0, 1, 2]` | spot check |
| `2 _3` | `reverse rank 1 asc` | `shape [2, 3] [2, 1, 0, 5, 4, 3]` | witness |
| `_2 _3` | `reverse reverse rank 1 asc` | `shape [2, 3] [5, 4, 3, 2, 1, 0]` | spot check |
| `_3` | `reverse asc` | `[2, 1, 0]` | spot check |

Each of these earlier phrases covers one sign pattern, and the reader, not the phrase, picks the mirror from the signs. Every mirror adds `abs` and `reverse` to the cumsum phrase's leaves. The two that reverse the trailing axis also bill the modifier `rank`, which is `native-only`, and the literal `1` passed to it, so the checked `2 _3` repair bills nine leaves for one sign pattern. [Section 5](#5-sign-independent-rank-two-candidate) shows a checked phrase that selects both orientations from the signs.

Point 1 cannot be checked in, because `pixi run test-primitive-basis-mojj` fails any trial with a phrase that raises. [iota-witness.mojj](iota-witness.mojj) runs the `abs` form instead:

```text
ext is 2 _3
mag is abs ext
ones is mag reshape increment 0
asc is mag reshape decrement numpy.cumsum ones
asc
reverse rank 1 asc
i. ext
```

`asc` prints the ascending `shape [2, 3] [0, 1, 2, 3, 4, 5]`, and `reverse rank 1 asc` prints the same line as `i. 2 _3`, `shape [2, 3] [2, 1, 0, 5, 4, 3]`.

### 4. Avoiding `numpy.cumsum`

No checked-in sentence produces `0 … n−1` without a scan leaf. A spot check with J's running sum prints the same line as `i. 2 3`:

```text
2 3 reshape decrement plus insert prefix ravel 2 3 reshape increment 0
```

`ravel` is required: without it, `plus insert prefix` sums leading-axis items and returns `shape [2, 3] [1, 1, 1, 2, 2, 2]`. This route trades `numpy.cumsum` for `plus`, `insert`, `prefix`, and `ravel`. `prefix` is still `native-only`, so the scan moves into a modifier rather than disappearing.

### 5. Sign-independent rank-two candidate

[iota-signed-rank2.mojj](iota-signed-rank2.mojj) checks one phrase on two-element integer extent vectors. It first constructs the ascending Int64 grid from the magnitudes, then lets the signs select its row and column orientations:

```text
source is 2 _3
mag is abs source
asc is mag reshape decrement numpy.cumsum mag reshape increment 0
negative is source less 0
rows is (head negative) gather (asc laminate reverse asc)
derived is (tail negative) gather (rows laminate reverse rank 1 rows)
derived
iota source
```

`laminate` puts the unchanged and reversed grids on a new leading axis. The Boolean sign becomes a `gather` index: false selects the unchanged grid, true selects the reversed one. `reverse` changes row order; `reverse rank 1` changes column order within each row. The intended result preserves the magnitude shape, including when an axis has length one or zero. It needs no coordinate division or remainder. `iota` appears only in the oracle, never in the derivation.

The phrase uses **14 distinct billed leaves**: monadic `abs`, `increment`, `numpy.cumsum`, `decrement`, `head`, `tail`, and `reverse`; dyadic `reshape`, `less`, `gather`, and `laminate`; the modifier `rank`; and literals `0` and `1` (the latter is the rank argument). `numpy.cumsum` and `rank` remain `native-only` in the inventory. This count does not establish minimality or a reduction to the thirteen-leaf transpose basis. The validation-only `ravel`, dyadic `append`, and native `iota` are not derivation leaves.

The file has 17 distinct extent vectors, plus five repeated empty inputs for dtype probes:

| Verified coverage | Extent vectors | Distinct inputs |
| --- | --- | --- |
| Four nondegenerate sign quadrants | `2 3`, `_2 3`, `2 _3`, `_2 _3` | 4 |
| Singleton row or column | `1 3`, `_1 _3`, `2 1`, `_2 _1` | 4 |
| One site, all sign choices | `1 1`, `_1 1`, `1 _1`, `_1 _1` | 4 |
| Either axis zero with a signed surviving axis, or both axes zero | `0 3`, `0 _3`, `2 0`, `_2 0`, `0 0` | 5 |

Every direct pair matched native `iota`, including the distinction between `shape [0, 3] []`, `shape [2, 0] []`, and `shape [0, 0] []`. Empty displays hide dtype, so five additional `source is` blocks compare `(ravel derived) append 1` with `(ravel iota source) append 1`: Int64 prints `[1]`, Float64 would print `[1.0]`, and Bool would print `[True]`. These probes are separate because the runner requires every display within a block to match.

Run only this file, without native sweeps or core gates:

```sh
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/iota-signed-rank2.mojj
```

**Verified December 11, 2026.** The scoped run passed all 22 blocks and 44
displays. Seventeen pairs checked shape and ordered values, including all four
sign quadrants. Five further pairs distinguished the dtype of an empty result.
A separate calculation from the signed row and column coordinates reproduced
all 44 displays. The 12 nonempty shapes covered 38 grid atoms per side.

An empty leading axis also exposes an allocation difference. For shape `0 × Int.MAX`, native `iota` can return an empty grid. In the candidate, `reverse rank 1` calls [rank_monad](../../../src/mojj/array_modifiers.mojo), which builds a prototype row of length `Int.MAX` for the empty frame. The candidate is therefore unsuitable for that input. This follows from the allocation path; the trial does not attempt the allocation.

The verified domain consists of the 17 extent vectors above. Scalar controls, empty or longer extent lists, float near-integer controls, higher-rank controls, Int64 boundary values, allocation limits, and error equivalence are outside this trial. No performance or optimization claim is made.

### 6. Signed mixed-radix fold

[iota-fold.mojj](iota-fold.mojj) builds one axis at a time from right to left.
The scalar seed is zero. For a signed nonzero extent `n`, scan `abs n` integer
ones, add the smaller of `n` and `_1`, then take absolute values. For `3`
this gives `0 1 2`. For `_3` it gives `2 1 0`.

Suppose the suffix grid already lists its offsets in display order and has
`m` atoms. Each digit `d` picks the block starting at `d * m`. Adding the
suffix grid to every block start with `plus table` and ravelling gives the
extended offsets in row-major order. Taking the product of the suffix shape
also gives the right stride for the scalar seed, whose shape is empty.
An empty extent list leaves the seed alone. The final reshape restores the
absolute dimensions.

The first reshape uses an Int64 unit to recover the validated dimensions
before computing orientation from the original signs. If any dimension is
zero, all fold controls become zero. This avoids constructing a huge suffix
for `0 × Int.MAX`. The final reshape still sees both dimensions. The typed
[replay](iota-fold.mojo) uses the same vector-rank rule as the native word for
framed controls. The four CLI examples call the cell phrase directly.

```sh
B=tests/trials/primitive-basis
pixi run mojo run --fp-mode contract=off -I src "$B/iota-fold.mojo"
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj "$B/iota-fold.mojj"
python3 -B "$B/iota-fold-check.py"
```

The native sweep compares Int64 storage, shape and every atom against
`Iota.monad` for all 2,801 vectors of length zero through four over −3 through
3. Additional controls cover scalars, Bool, near-integer floats, empty frames,
mixed cell shapes, a 65-axis grid and zero next to extreme extents. Both
routes must reject eight invalid controls, including overflow and nonfinite
values. The [dependency check](iota-fold-check.py) expands the named verbs
and checks the staged expressions against the typed replay. It bills 17
distinct leaves for the cell, 18 with rank, including literals, both uses
of insert and the inclusive `numpy.cumsum` scan.

### 7. Counting with empty rows

The [empty-row construction](empty-rows.md) has a four-leaf core for
nonnegative scalar counts. A right fold appends the current shape of
its accumulator, starting from the empty vector. The signed extension
constructs the same digits as the [named definition](iota-digits.mojj)
without discarding a seed. Both versions can build the trailing axes
first and combine their offsets with a table.

## Verdict

The scan-based fold in section 6 eliminates the `iota` leaf on the tested inputs. It handles
the empty leading axis that defeated the rank-two phrase. It still allocates
a full-size array just to obtain the dimensions and constructs intermediate
tables. Large nonempty grids can exhaust resources earlier than the native
word. Exact diagnostics, all control representations and substitution inside
arbitrary source remain open. This experiment does not change the production
implementation or the phrase-selection totals.

For a transpose site vector, signs are irrelevant. On `3 2` and `0 2`,
`decrement numpy.cumsum outShape reshape increment 0` matches
`iota times insert outShape`. Under the original rank-two accounting this
swap raises the transpose count from thirteen to fifteen. The next question
is whether the basis can reuse an existing scan cheaply across several
phrases.
