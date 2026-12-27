# Public Mojj meanings — primitive-basis inventory

Structured census for [PRIMITIVE-BASIS](../../../docs/PRIMITIVE-BASIS.md) step 3. SPUC / tally lower bound: [shape-lower-bound.md](shape-lower-bound.md) (native check: [shape.mojo](shape.mojo)). Sources: [SYNTAX](../../../docs/SYNTAX.md), [docs/inventory](../../../docs/inventory/README.md), and `import mojj` exports in [`__init__.mojo`](../../../src/mojj/__init__.mojo). Aliases (e.g. `negate` → `minus`) are omitted; one canonical name per meaning.

**Status** (exactly one per row):

| Status | Meaning |
| --- | --- |
| `derived` | Built-in phrase with a definition available through `bin/mojj explain --definition`. |
| `native-only` | No trial linked here. This status does not establish that a meaning is primitive. |
| `trial-linked` | A linked trial or study covers at least part of the row. It may use the word as a leaf or cover only one valence. |
| `open` | Minimality or full-word semantics (extra valences, dtypes, empty cases) still open in PRIMITIVE-BASIS. |

**Valence**: `M` monad, `D` dyad, `MD` ambivalent, `—` modifier/conjunction/adverb, `API` typed `mojj` export without a phrase word.

---

## Selectors and cap

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `left` | MD | trial-linked | Swap the arguments of `right` — [wiring.mojj](wiring.mojj). |
| `right` | MD | trial-linked | Also spelled `identity`. Swap the arguments of `left` — [wiring.mojj](wiring.mojj). |
| `cap` | — | trial-linked | Fork marker. The parser builds the same composition as `of` — [wiring.mojj](wiring.mojj). |

## Core arithmetic

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `plus` | MD | trial-linked | Dyad addition; monad identity — [arithmetic.mojj](arithmetic.mojj), [increment.mojj](increment.mojj), [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj), [fliplr.mojj](fliplr.mojj), [flipud.mojj](flipud.mojj), [flip-rank2-all.mojj](flip-rank2-all.mojj). |
| `minus` | MD | trial-linked | Monad negate; dyad subtract — [fliplr.mojj](fliplr.mojj), [flipud.mojj](flipud.mojj), [reverse-1d.mojj](reverse-1d.mojj), [reverse-2d.mojj](reverse-2d.mojj). |
| `times` | MD | trial-linked | Multiply by integer one or by the left argument — [arithmetic.mojj](arithmetic.mojj), [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj), [fliplr.mojj](fliplr.mojj), [flipud.mojj](flipud.mojj), [flip-rank2-all.mojj](flip-rank2-all.mojj). |
| `sign` | M | trial-linked | Sign, also unary `*` — [arithmetic.mojj](arithmetic.mojj). |
| `divide` | MD | trial-linked | Monad reciprocal; dyad Float64 division — [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj), [fliplr.mojj](fliplr.mojj), [flipud.mojj](flipud.mojj), [flip-rank2-all.mojj](flip-rank2-all.mojj). |
| `square` | M | trial-linked | Square — [arithmetic.mojj](arithmetic.mojj), [boolean.mojj](boolean.mojj). |
| `double` | M | trial-linked | Double — [arithmetic.mojj](arithmetic.mojj), [boolean.mojj](boolean.mojj). |
| `sqrt` | M | trial-linked | Positive scalar square root via exponent 0.5 — [scalar-derivations.mojj](scalar-derivations.mojj). |
| `root` | MD | trial-linked | Square root by default, or principal real nth root — [arithmetic.mojj](arithmetic.mojj). |

## Comparisons and Boolean dyads

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `equal` | D | trial-linked | Elementwise equality; neither direction is `less` on the integer cases — [scalar-derivations.mojj](scalar-derivations.mojj). |
| `unequal` | D | trial-linked | Elementwise inequality via `complement of equal` — [scalar-derivations.mojj](scalar-derivations.mojj). |
| `less` | D | trial-linked | Integer/bit order — basis for gates in [boolean.mojj](boolean.mojj). |
| `greater` | D | trial-linked | Elementwise greater-than via `less reflex` — [scalar-derivations.mojj](scalar-derivations.mojj). |
| `decrement` | M | trial-linked | Monad decrement via `minus bind 1` on success — [scalar-derivations.mojj](scalar-derivations.mojj); integer overflow reports `decrement`, not `subtraction`. |
| `less_equal` | D | trial-linked | At most — [comparison-reflect.mojj](comparison-reflect.mojj). |
| `increment` | M | trial-linked | Scalar increment is `plus bind 1` on success; integer overflow reports `increment`, not `addition` — [increment.mojj](increment.mojj). |
| `greater_equal` | D | trial-linked | At least — [comparison-reflect.mojj](comparison-reflect.mojj). |
| `match` | D | trial-linked | Dyad whole-array match, compared with `equal` on scalar integers — [scalar-derivations.mojj](scalar-derivations.mojj). |
| `halve` | M | trial-linked | Float64 half — [arithmetic.mojj](arithmetic.mojj). |
| `complement` | M | trial-linked | One minus (bit negation on domain) — [boolean.mojj](boolean.mojj). |
| `and` | D | trial-linked | Boolean AND — [boolean.mojj](boolean.mojj). |
| `or` | D | trial-linked | Boolean OR — [boolean.mojj](boolean.mojj). |
| `nand` | D | trial-linked | Boolean NAND — [boolean.mojj](boolean.mojj). |
| `nor` | D | trial-linked | Boolean NOR — [boolean.mojj](boolean.mojj). |

## Extrema, magnitude, exponentials (J verbs)

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `floor` | M | trial-linked | Floor — [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj), [fliplr.mojj](fliplr.mojj), [flipud.mojj](flipud.mojj), [flip-rank2-all.mojj](flip-rank2-all.mojj), [arithmetic.mojj](arithmetic.mojj). |
| `minimum` | D | trial-linked | Minimum — [arithmetic.mojj](arithmetic.mojj). |
| `ceiling` | M | trial-linked | Ceiling — [arithmetic.mojj](arithmetic.mojj). |
| `maximum` | D | trial-linked | Maximum — [arithmetic.mojj](arithmetic.mojj). |
| `abs` | M | trial-linked | Monadic magnitude via `negate maximum right` on a negative integer — [scalar-derivations.mojj](scalar-derivations.mojj). |
| `residue` | D | trial-linked | Modulo/coordinate split — [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj), [fliplr.mojj](fliplr.mojj), [flipud.mojj](flipud.mojj), [flip-rank2-all.mojj](flip-rank2-all.mojj). |
| `power` | MD | trial-linked | Monad exp compared with base e raised to the sample exponent — [scalar-derivations.mojj](scalar-derivations.mojj); dyad power. |
| `log` | MD | trial-linked | Monad ln; dyadic base change compared with a quotient of monadic logs — [scalar-derivations.mojj](scalar-derivations.mojj). |
| `circle` | MD | trial-linked | Monad multiplication by π via `times` — [scalar-derivations.mojj](scalar-derivations.mojj); dyad circular/hyperbolic selector. |
| `sin` | M | derived | Expands to `1&o.` per [SYNTAX](../../../docs/SYNTAX.md). |
| `cos` | M | derived | Expands to `2&o.`. |

## Reductions and table verbs

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `sum` | MD | derived | `+/` insertion; dyad addition table. |
| `mean` | MD | derived | Fork `(+/ % #)`; documented in [SYNTAX](../../../docs/SYNTAX.md). |
| `dot` | D | derived | `+/ . *` contraction of last/first axes. |
| `tally` | M | trial-linked | Monad leading count — [tally.mojj](tally.mojj), [reverse-1d.mojj](reverse-1d.mojj); needs capability outside SPUC — [shape-lower-bound.md](shape-lower-bound.md). |
| `copy` | D | trial-linked | Replication or filtering — [copy-scalar.mojj](copy-scalar.mojj). |

## Modifiers and composition

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `of` | — | trial-linked | Whole-result composition via a capped fork — [wiring.mojj](wiring.mojj). |
| `atop` | — | trial-linked | Compose at the right verb's ranks, shown for scalar plus — [wiring.mojj](wiring.mojj). |
| `insert` | — | trial-linked | Right-grouped `/` — site grid in [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj), [fliplr.mojj](fliplr.mojj), [flipud.mojj](flipud.mojj), [flip-rank2-all.mojj](flip-rank2-all.mojj). |
| `bind` | — | trial-linked | `&` — [tally.mojj](tally.mojj), [arithmetic.mojj](arithmetic.mojj). |
| `reflex` | — | trial-linked | `~` — [arithmetic.mojj](arithmetic.mojj). |
| `repeat` | — | trial-linked | Unroll zero and two applications — [wiring.mojj](wiring.mojj). |
| `rank` | — | trial-linked | Scalar cells and corresponding items — [wiring.mojj](wiring.mojj), [assemble-items.mojj](assemble-items.mojj). |
| `derivative` | — | native-only | Differentiate a supported scalar phrase, as in `square derivative`. |
| `.` | — | native-only | Combine two verbs in a contraction, as in `+/ . *`. |
| `axis` | — | native-only | Dimension selector for supported array verbs. |
| `flood` | — | native-only | Priority region growth conjunction. |
| `prefix` | — | trial-linked | Leaf for inclusive scans — [scan-reductions.mojj](scan-reductions.mojj). |
| `suffix` | — | native-only | `\.` suffixes / window complements. |

## Shape and construction

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `shape` | M | trial-linked | Shape — [tally.mojj](tally.mojj), [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj), [fliplr.mojj](fliplr.mojj), [flipud.mojj](flipud.mojj), [flip-rank2-all.mojj](flip-rank2-all.mojj), [reverse-1d.mojj](reverse-1d.mojj), [reverse-2d.mojj](reverse-2d.mojj); sufficiency for tally — [shape-lower-bound.md](shape-lower-bound.md). |
| `reshape` | D | trial-linked | Dyad arm of `$` — [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj), [fliplr.mojj](fliplr.mojj), [flipud.mojj](flipud.mojj), [flip-rank2-all.mojj](flip-rank2-all.mojj), [reverse-1d.mojj](reverse-1d.mojj), [reverse-2d.mojj](reverse-2d.mojj). |
| `iota` | M | trial-linked | Integer index grid — [signed fold without iota](iota-open.md#6-signed-mixed-radix-fold), [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj), [fliplr.mojj](fliplr.mojj), [flipud.mojj](flipud.mojj), [flip-rank2-all.mojj](flip-rank2-all.mojj), [reverse-1d.mojj](reverse-1d.mojj), [reverse-2d.mojj](reverse-2d.mojj). |
| `ravel` | M | trial-linked | Ravel — [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj), [fliplr.mojj](fliplr.mojj), [flipud.mojj](flipud.mojj), [flip-rank2-all.mojj](flip-rank2-all.mojj), [reverse-1d.mojj](reverse-1d.mojj), [reverse-2d.mojj](reverse-2d.mojj), [reindex.mojo](reindex.mojo). |
| `append` | D | trial-linked | Dyad `,` — [tally.mojj](tally.mojj). |
| `stitch` | MD | trial-linked | Table by reshape, item-wise join by `append rank _1` — [assemble-items.mojj](assemble-items.mojj). |
| `laminate` | MD | trial-linked | Add a leading axis or append whole items — [assemble-items.mojj](assemble-items.mojj). |

## Indexing, slice, reorder (J array)

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `gather` | D | trial-linked | Gather by index — [reindex.mojo](reindex.mojo), [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj), [fliplr.mojj](fliplr.mojj), [flipud.mojj](flipud.mojj), [flip-rank2-all.mojj](flip-rank2-all.mojj), [swapaxes-rank2.mojj](swapaxes-rank2.mojj), [reverse-1d.mojj](reverse-1d.mojj), [reverse-2d.mojj](reverse-2d.mojj). |
| `head` | M | trial-linked | First item / `{.` — [tally.mojj](tally.mojj), [flipud.mojj](flipud.mojj), [transpose-rank3.mojj](transpose-rank3.mojj). |
| `take` | D | trial-linked | Take items — [moveaxis-single.mojj](moveaxis-single.mojj). |
| `tail` | M | trial-linked | Tail item — [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj), [fliplr.mojj](fliplr.mojj), [flipud.mojj](flipud.mojj), [flip-rank2-all.mojj](flip-rank2-all.mojj). |
| `drop` | D | trial-linked | Keep the opposite end with signed take for Int64 scalar or vector counts — [drop-take.mojj](drop-take.mojj). |
| `behead` | M | trial-linked | Bind the drop count to `1` — [drop-take.mojj](drop-take.mojj). |
| `curtail` | M | trial-linked | Bind the drop count to `_1` — [drop-take.mojj](drop-take.mojj). |
| `reverse` | M | trial-linked | Reverse — [transpose.mojj](transpose.mojj), [reverse-1d.mojj](reverse-1d.mojj), [reverse-2d.mojj](reverse-2d.mojj). |
| `rotate` | D | trial-linked | Rotate items — [flip-single-axis.mojj](flip-single-axis.mojj). |
| `transpose` | MD | trial-linked | J `|:` — [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj); separate from `numpy.transpose`. |

## Dense linear algebra

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `diagonal` | M | trial-linked | Main diagonal of a matrix — [diagonal-gather.mojj](diagonal-gather.mojj). |
| `matmul` | D | native-only | Float64 matrix product; backend-dependent bits keep it outside the phrase basis — [matmul-open.md](matmul-open.md). |
| `solve` | D | native-only | Linear solve `A x = b`. |
| `matmul_native` | API | native-only | Explicit portable matmul kernel export. |
| `load_openblas_matmul` | API | native-only | Optional OpenBLAS provider. |

## NumPy-style binary (broadcast)

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `numpy.add` | D | trial-linked | Wrapping addition leaf for integral sums — [scan-reductions.mojj](scan-reductions.mojj). |
| `numpy.subtract` | D | trial-linked | Numeric difference leaf — [scan-reductions.mojj](scan-reductions.mojj). |
| `numpy.multiply` | D | trial-linked | Wrapping multiplication leaf for integral products — [scan-reductions.mojj](scan-reductions.mojj). |
| `numpy.divide` | D | trial-linked | Float64 division leaf for reciprocal and infinity — [float-fields.mojj](float-fields.mojj). |
| `numpy.maximum` | D | trial-linked | Float64 maximum via negated minimum, with trailing broadcast — [maximum-minimum.mojj](maximum-minimum.mojj). |
| `numpy.minimum` | D | trial-linked | Leaf selecting the negative part, with a negative-zero bound — [log-sigmoid.mojj](log-sigmoid.mojj). |
| `numpy.copysign` | D | trial-linked | Float64 sign transfer leaf for magnitude and signed one — [float-fields.mojj](float-fields.mojj). |
| `numpy.arctan2` | D | native-only | Two-argument arctangent. |
| `numpy.hypot` | D | native-only | Hypotenuse. |
| `numpy.logaddexp` | D | trial-linked | Leaf adding one in log space — [log-sigmoid.mojj](log-sigmoid.mojj). |
| `numpy.nextafter` | D | native-only | Next representable float. |
| `numpy.fmod` | D | native-only | Floating remainder. |
| `numpy.heaviside` | D | native-only | Heaviside step. |
| `numpy.power` | D | native-only | Elementwise power (NumPy semantics). |
| `scipy.special.rel_entr` | D | native-only | Relative entropy term. |
| `scipy.special.xlogy` | D | native-only | x log y. |
| `scipy.special.xlog1py` | D | native-only | x log(1 + y). |

## NumPy-style unary (phrase words)

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `numpy.absolute` | M | trial-linked | Copy a positive sign onto each Float64 atom — [float-fields.mojj](float-fields.mojj). |
| `numpy.sqrt` | M | native-only | Square root. |
| `numpy.square` | M | trial-linked | Same monad idea as J `square` on floats — [arithmetic.mojj](arithmetic.mojj). |
| `numpy.exp` | M | trial-linked | Leaf evaluated only at nonpositive arguments in the correction — [log-sigmoid.mojj](log-sigmoid.mojj). |
| `numpy.expm1` | M | native-only | exp(x) − 1. |
| `numpy.log` | M | native-only | Natural log. |
| `numpy.log1p` | M | trial-linked | Leaf preserving a small positive increment — [log-sigmoid.mojj](log-sigmoid.mojj). |
| `numpy.log2` | M | native-only | Base-2 log. |
| `numpy.log10` | M | native-only | Base-10 log. |
| `numpy.exp2` | M | native-only | 2**x. |
| `numpy.sin` | M | native-only | Sine. |
| `numpy.cos` | M | native-only | Cosine. |
| `numpy.tan` | M | native-only | Tangent. |
| `numpy.sinh` | M | native-only | Hyperbolic sine. |
| `numpy.cosh` | M | native-only | Hyperbolic cosine. |
| `numpy.tanh` | M | native-only | Hyperbolic tangent. |
| `numpy.arcsin` | M | native-only | Arcsine. |
| `numpy.arccos` | M | native-only | Arccosine. |
| `numpy.arctan` | M | native-only | Arctangent. |
| `numpy.asinh` | M | native-only | Inverse hyperbolic sine. |
| `numpy.acosh` | M | native-only | Inverse hyperbolic cosine. |
| `numpy.atanh` | M | native-only | Inverse hyperbolic tangent. |
| `numpy.sign` | M | trial-linked | Select signed one except for NaNs and signed zeros — [float-fields.mojj](float-fields.mojj). |
| `numpy.floor` | M | native-only | Floor. |
| `numpy.ceil` | M | native-only | Ceiling. |
| `numpy.trunc` | M | native-only | Truncate toward zero. |
| `numpy.rint` | M | native-only | Round to even. |
| `numpy.cbrt` | M | native-only | Cube root. |
| `numpy.reciprocal` | M | trial-linked | Divide one by each Float64 atom — [float-fields.mojj](float-fields.mojj). |
| `numpy.negative` | M | trial-linked | Negate on Float64 and representable Int64 results — [shared-scalars.mojj](shared-scalars.mojj). |
| `numpy.positive` | M | trial-linked | Identity on Float64 and Int64 — [shared-scalars.mojj](shared-scalars.mojj). |
| `numpy.deg2rad` | M | native-only | Degrees to radians. |
| `numpy.rad2deg` | M | native-only | Radians to degrees. |
| `numpy.sinc` | M | native-only | Normalized sinc. |
| `numpy.spacing` | M | native-only | Distance to next float. |
| `numpy.nan_to_num` | M | native-only | Replace NaN/inf per NumPy rules. |
| `numpy.angle` | M | trial-linked | Multiply the sign bit by π and pass through NaNs — [float-fields.mojj](float-fields.mojj). |
| `numpy.conjugate` | M | trial-linked | Identity on Float64 and Int64 — [shared-scalars.mojj](shared-scalars.mojj). |
| `numpy.real` | M | trial-linked | Identity on Bool, Int64 and Float64 — [shared-scalars.mojj](shared-scalars.mojj). |
| `numpy.imag` | M | trial-linked | Reshape Float64 zero to the input shape — [float-fields.mojj](float-fields.mojj). |
| `numpy.i0` | M | native-only | Modified Bessel I0. |
| `scipy.special.expit` | M | trial-linked | Float64 sigmoid via reciprocal, increment, exp and negation — [scientific-recipes.mojj](scientific-recipes.mojj). |
| `scipy.special.log_expit` | M | trial-linked | Negative part minus a correction shared by both signs — [log-sigmoid.mojj](log-sigmoid.mojj). |
| `scipy.special.logit` | M | native-only | Log odds. |
| `scipy.special.erf` | M | native-only | Error function. |
| `scipy.special.erfc` | M | native-only | Complementary error function. |
| `scipy.special.ndtr` | M | native-only | Normal CDF. |
| `scipy.special.exprel` | M | native-only | (exp x − 1) / x. |
| `scipy.special.softplus` | M | trial-linked | Reflect log sigmoid or fix the second logaddexp argument at zero — [log-sigmoid.mojj](log-sigmoid.mojj). |
| `scipy.special.entr` | M | native-only | −x log x entropy term. |
| `scipy.special.i0` | M | native-only | Unscaled I0. |
| `scipy.special.i0e` | M | native-only | Scaled I0e. |
| `scipy.special.i1` | M | native-only | Modified Bessel I1. |
| `scipy.special.i1e` | M | native-only | Scaled I1e. |
| `scipy.special.cbrt` | M | native-only | SciPy cube root kernel. |
| `scipy.special.log1p` | M | native-only | SciPy log1p kernel. |

## NumPy-style axis reductions and scans

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `numpy.sum` | M | trial-linked | Wrapping whole-array sums of Int64 and Bool — [scan-reductions.mojj](scan-reductions.mojj). |
| `numpy.mean` | M | trial-linked | Whole Float64 sum over atom count with an empty-input guard — [centered.mojj](centered.mojj). |
| `numpy.prod` | M | trial-linked | Wrapping integral products and left-ordered Float64 products — [scan-reductions.mojj](scan-reductions.mojj). |
| `numpy.diff` | M | trial-linked | Last-axis numeric differences and Bool changes — [scan-reductions.mojj](scan-reductions.mojj). |
| `numpy.cumsum` | M | trial-linked | Flattened prefix sums with dtype-specific order — [scan-reductions.mojj](scan-reductions.mojj). |
| `numpy.cumprod` | M | trial-linked | Flattened prefix products with dtype-specific order — [scan-reductions.mojj](scan-reductions.mojj). |
| `numpy.min` | M | trial-linked | Float64 minimum leaf for range — [scan-reductions.mojj](scan-reductions.mojj). |
| `numpy.max` | M | trial-linked | Float64 maximum leaf for range — [scan-reductions.mojj](scan-reductions.mojj). |
| `numpy.var` | M | trial-linked | Average squared deviations from the whole-array Float64 mean — [centered.mojj](centered.mojj). |
| `numpy.std` | M | trial-linked | Square root of variance with the same axis — [shared-scalars.mojj](shared-scalars.mojj). |
| `numpy.nanmin` | M | trial-linked | Minimum after filtering NaNs unless all atoms are NaN — [nan-reductions.mojj](nan-reductions.mojj). |
| `numpy.nanmax` | M | trial-linked | Maximum after filtering NaNs unless all atoms are NaN — [nan-reductions.mojj](nan-reductions.mojj). |
| `numpy.nansum` | M | trial-linked | Replace NaNs with zero before a whole Float64 sum — [nan-reductions.mojj](nan-reductions.mojj). |
| `numpy.nanmean` | M | trial-linked | Divide the NaN-aware sum by the valid count, selecting NaN for zero count — [nan-reductions.mojj](nan-reductions.mojj). |
| `numpy.nanprod` | M | trial-linked | Replace NaNs with one before a whole Float64 product — [nan-reductions.mojj](nan-reductions.mojj). |
| `numpy.ptp` | M | trial-linked | Whole-array Float64 maximum minus minimum — [scan-reductions.mojj](scan-reductions.mojj). |
| `numpy.argmin` | M | trial-linked | First ascending index, selecting the first NaN when present — [order-reductions.mojj](order-reductions.mojj). |
| `numpy.argmax` | M | trial-linked | Last stable index in reversed order mapped back to the first maximum — [order-reductions.mojj](order-reductions.mojj). |
| `numpy.any` | M | trial-linked | Negate all of the negated atoms — [truth-reductions.mojj](truth-reductions.mojj). |
| `numpy.all` | M | trial-linked | Negate any of the negated atoms — [truth-reductions.mojj](truth-reductions.mojj). |
| `numpy.count_nonzero` | M | trial-linked | Sum the twice-negated atoms — [truth-reductions.mojj](truth-reductions.mojj). |
| `numpy.average` | MD | trial-linked | Bare monad via [guarded mean](average-guards.mojj). Explicit axes and weighted calls have [additional requirements](numpy-average-mean.md). |

## Boolean predicates (elementwise)

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `numpy.isfinite` | M | trial-linked | `numpy.isinf nor numpy.isnan` — [scientific-recipes.mojj](scientific-recipes.mojj). |
| `numpy.isinf` | M | trial-linked | Compare magnitude with positive infinity — [float-fields.mojj](float-fields.mojj). |
| `numpy.isnan` | M | trial-linked | Compare each atom with itself for inequality — [float-fields.mojj](float-fields.mojj). |
| `numpy.signbit` | M | trial-linked | Compare a signed one with zero — [float-fields.mojj](float-fields.mojj). |
| `numpy.isposinf` | M | trial-linked | `numpy.isinf and (numpy.logical_not of numpy.signbit)` — [scientific-recipes.mojj](scientific-recipes.mojj). |
| `numpy.isneginf` | M | trial-linked | `numpy.isinf and numpy.signbit` — [scientific-recipes.mojj](scientific-recipes.mojj). |
| `numpy.logical_not` | M | trial-linked | Leaf for truth conversion and negation — [truth-reductions.mojj](truth-reductions.mojj). |

## Axis permutation and flip

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `numpy.transpose` | M | trial-linked | Rank-2 and rank-3 full axis reverse — [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj); J `|:` on same trials. |
| `numpy_swapaxes` | API | trial-linked | Rank-2 axes `(0,1)` — [swapaxes-rank2.mojj](swapaxes-rank2.mojj), [swapaxes-rank2-compose.mojj](swapaxes-rank2-compose.mojj); typed export. |
| `numpy_moveaxis` | API | trial-linked | Rank-2 axes `0`↔`1` phrase — [moveaxis-rank2.mojj](moveaxis-rank2.mojj), [swapaxes-rank2.mojj](swapaxes-rank2.mojj); typed export unchanged. |
| `numpy.flip` | M | trial-linked | Rank-2 reverse all axes — [flip-rank2-all.mojj](flip-rank2-all.mojj), [flip-rank2-compose.mojj](flip-rank2-compose.mojj). |
| `numpy.flipud` | M | trial-linked | Rank-2 axis 0 — [flipud.mojj](flipud.mojj), [reverse-2d.mojj](reverse-2d.mojj) (J `|.` leading-axis mirror). |
| `numpy.fliplr` | M | trial-linked | Rank-2 axis 1 — [fliplr.mojj](fliplr.mojj); composition witness [rot90.mojj](rot90.mojj) with `numpy.transpose`. |

## Sort, take, search

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `numpy.sort` | M | trial-linked | Gather each vector in stable index order — [order-reductions.mojj](order-reductions.mojj). |
| `numpy.argsort` | M | trial-linked | Stable ordering leaf for sort and extremum indices — [order-reductions.mojj](order-reductions.mojj). |
| `numpy.take` | D | trial-linked | Flat gather — [reindex.mojo](reindex.mojo). |
| `numpy.take_along_axis` | D | trial-linked | Equal row counts, last axis — [take-along-rows.mojj](take-along-rows.mojj). |
| `numpy.searchsorted` | D | native-only | Binary search insertion indices. |

## Signal, interp, join, where

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `numpy.convolve` | D | native-only | 1-D full convolution. |
| `numpy.correlate` | D | native-only | 1-D correlation (valid default). |
| `numpy.gradient` | M | trial-linked | One-sided edge differences and centered interior differences — [sampled.mojj](sampled.mojj). |
| `numpy_interp` | API | native-only | 1-D linear interpolation (typed). |
| `numpy_where` | API | native-only | Ternary select (typed). |
| `numpy_concatenate` | API | native-only | Join along axis (typed). |
| `numpy_stack` | API | native-only | Stack with new axis (typed). |

## Integration and normalization

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `numpy.trapezoid` | M | trial-linked | Pairwise sum of adjacent panel areas — [sampled.mojj](sampled.mojj). |
| `scipy.integrate.trapezoid` | M | trial-linked | Same unit-spaced panels as numpy.trapezoid — [sampled.mojj](sampled.mojj). |
| `scipy.integrate.cumulative_trapezoid` | M | trial-linked | Cumulative sum of adjacent panel areas — [sampled.mojj](sampled.mojj). |
| `scipy.integrate.simpson` | M | native-only | Simpson rule on uniform grid. |
| `scipy.special.logsumexp` | M | native-only | Log-sum-exp reduction. |
| `scipy.special.softmax` | M | native-only | Softmax probabilities. |
| `scipy.special.log_softmax` | M | native-only | Log-softmax. |
| `trapezoid` | API | native-only | Vector/list trapezoid ([inventory](../../../docs/inventory/README.md)). |
| `cumulative_trapezoid` | API | native-only | Vector cumulative trapezoid. |
| `diff` | API | native-only | Vector first differences. |

## Sparse, spatial, bit utilities

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `scipy_sparse_csr_matvec` | API | native-only | CSR matrix–vector product. |
| `scipy_spatial_distance_cityblock` | API | native-only | L1 distance. |
| `scipy_spatial_distance_euclidean` | API | native-only | L2 distance. |
| `scipy_spatial_distance_sqeuclidean` | API | native-only | Squared L2 distance. |
| `scipy_spatial_distance_chebyshev` | API | native-only | L∞ distance. |
| `scipy_spatial_distance_canberra` | API | native-only | Canberra metric. |
| `scipy_spatial_distance_braycurtis` | API | native-only | Bray–Curtis distance. |
| `packbits` | API | native-only | Pack Int bits to UInt8. |
| `unpackbits` | API | native-only | Unpack bits MSB-first. |
| `binary_repr` | API | native-only | Signed binary string. |

## Basis-wide (not a single word)

| Topic | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| Whole-language primitive basis | — | trial-linked | [whole-language-ledger.md](whole-language-ledger.md) — phrase union and gaps documented; minimum cardinality unproven ([backlog](derivation-backlog.md#whole-language-primitive-basis)). |
| Shape vs SPUC (tally lower bound) | — | trial-linked | [shape-lower-bound.md](shape-lower-bound.md) · [shape.mojo](shape.mojo). |
| Paired operations (`square` / `nand`, `tally` / `copy`, …) | — | trial-linked | [ambivalent-verbs-ledger.md](ambivalent-verbs-ledger.md) — per-valence coverage ledger; dyad gaps listed ([backlog](derivation-backlog.md#ambivalent-public-verbs)). |
| Upstream NumPy/SciPy census | — | native-only | [scientific.csv](../../../docs/inventory/scientific.csv) — porting fit, not phrase inventory. |
