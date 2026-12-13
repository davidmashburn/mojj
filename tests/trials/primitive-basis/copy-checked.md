# Checked copy by cumulative ends

[The staged Mojj recipe](copy-checked.mojj) implements the count-cell operation
behind dyadic `copy`. With counts `2 0 1` the cumulative ends are `2 2 3`.
Searching those ends from the left for output positions `1 2 3` gives indices
`0 0 2`. Gathering those items copies both atoms in each row, with result
`shape [3, 2] [10, 11, 10, 11, 30, 31]`.

The expression `curtail of shape of (ravel reshape (0 0 bind reshape))` obtains
the counts. It uses the flattened control as shape extents and retains a
trailing zero from the empty matrix. The same integer-control conversion runs
inside `reshape` and `copy`, including tolerant Float64 rounding and Int64 range
checks. The trailing zero lets the recipe read the validated Int64 counts from
the result shape with no data allocation. `items` reads the leading extent and
defaults to one for a scalar. A gather validates equal lengths when both
arguments are arrays. Scalar counts multiply by the number of source items.
Vector counts always sum, including when the source is a single atom. All
counts are nonnegative, so either fold direction reports overflow exactly when
the mathematical sum exceeds Int64.

On a nonempty array with copies to make, `numpy.cumsum` computes inclusive
ends with wrapping Int64 addition. Every prefix fits because the counts are
nonnegative and the recipe has already checked their sum, or their product with
the item count when expanding a scalar count. `numpy.searchsorted` locates the
first end at or after each one-based output position using Int64 binary search,
skipping zero-count items. A whole-cell `gather` preserves source dtype,
trailing shape, and atom bits. The scalar source path gathers one atom and
lets the last `reshape` repeat it. An empty array or a zero output count
suppresses both the scan and output positions. The final `reshape` sets the
leading output extent while preserving trailing axes, even for shapes such as
`[Int.MAX, 0]`. These paths avoid the comparison table and large empty-shape
failures in the earlier trials. [Scan implementation](../../../src/mojj/numpy_scans.mojo) · [Earlier copy trials](copy-scalar.md)

## Dependency count

The parser reports 25 distinct leaves over the result's transitive noun
assignments. `bind`, `of`, and the assignments follow the ledger's free wiring
rules. `floor` and `min` share a parser identity, as do `ravel` and `append`,
and `shape` and `reshape`. The scan and search use independent kernels with
no dependency on tally or copy.

| Class | Billed meanings |
| --- | --- |
| Verb M | `COMPLEMENT`, `CURTAIL`, `GREATER_EQUAL`, `HEAD`, `IOTA`, `LESS_EQUAL`, `NUMPY_CUMSUM`, `RAVEL_APPEND`, `SHAPE_RESHAPE` |
| Verb D | `AND`, `EQUAL`, `FLOOR_MIN`, `GATHER`, `LESS`, `NUMPY_SEARCHSORTED`, `OR`, `PLUS`, `RAVEL_APPEND`, `SHAPE_RESHAPE`, `TIMES`, `UNEQUAL` |
| Modifier M | `INSERT` |
| Bool literal | scalar `0`, scalar `1`, vector `[0,0]` |

The union with the 197-leaf proposal at `b476752` contains 199 concrete
leaves. The Bool scalar `0` and Bool vector `[0,0]` are the two additions.
That count covers the recorded recipes, whose unresolved targets remain.

## Domain and limits

The staged recipe covers direct scalar and vector count cells when its
intermediate arrays fit. A typed wrapper supplies the public rank pair
`(1, whole noun)` using Mojj's existing rank implementation, so it exercises
higher-rank count frames, padded cells and empty-frame prototypes. Its rank
handling is outside the 25-leaf count. Expanding the tested recipe into one
authored verb exceeded the parser's 64-node limit. The trial supplies no
callable Mojj replacement that can be substituted under modifiers.

When the source is an array with atoms and the copy produces output items,
this method requires a dense Int64 noun with one position per output item.
The `iota` byte-count check caps that noun at `Int.MAX // size_of[Int]()`. Set
`m` to one more than that bound and use counts `[m, 0]` against the Bool
vector `[true, false]`. The trial confirms that `iota` reports `array storage
byte count overflows Int`. The native Bool byte-count check permits length
`m` because each output atom occupies fewer bytes than an Int64 position.
The native allocation remains untested. This representation bound applies
to the dense Int64 position method.

Both implementations reject invalid count types and lengths in the tested
cases. Diagnostics can differ because different words raise the errors. For
example, a negative count raises `shape axes must be nonnegative` in the
recipe and `copy counts must be nonnegative` in native copy.

## Dyadic mean

The parser expands `mean` to the fork `(plus insert) divide tally`. In the
dyad this computes `x (plus insert) y` divided by `x copy y`. The staged
copy is evaluated in the same place in the typed replay. Six bit-exact
successes and five matching rejections exercise that recomposition. The
denominator still presents the same callable-verb and position-size gaps,
so this is a bounded witness for `mean` D. Monadic `mean` uses the other
tally arm.

## Reproduction

`copy-checked.py` loads the Mojj recipe and expands aliases exactly as the CLI
does. In audit mode it counts leaves with the ledger parser probe. In replay
mode it generates a temporary typed module that evaluates each exact Mojj
assignment. [The Mojo driver](copy-checked.mojo) compares native and replayed
copy in 48,279 direct cell cases across rank 0–4, all extents 0–2, and Bool,
Int64 and Float64 controls and source nouns. It checks rejection, shape,
dtype, data, and Float64 bits, including signed zeros, payload NaNs,
infinities and a subnormal. Separate controls check rank frames, tolerant
rounding, extreme metadata-only shapes, and count and output shape overflow.

```sh
pixi run python3 -B tests/trials/primitive-basis/copy-checked.py --audit
pixi run python3 -B tests/trials/primitive-basis/copy-checked.py
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/copy-checked.mojj
```
