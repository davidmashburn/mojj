# Public Mojj meanings — primitive-basis inventory

Structured census for [PRIMITIVE-BASIS](../../../docs/PRIMITIVE-BASIS.md) step 3. SPUC / tally lower bound: [shape-lower-bound.md](shape-lower-bound.md) (native check: [shape.mojo](shape.mojo)). Sources: [SYNTAX](../../../docs/SYNTAX.md), [docs/inventory](../../../docs/inventory/README.md), and `import mojj` exports in [`__init__.mojo`](../../src/mojj/__init__.mojo). Aliases (e.g. `negate` → `minus`) are omitted; one canonical name per meaning.

**Status** (exactly one per row):

| Status | Meaning |
| --- | --- |
| `derived` | Documented as a composition of other public words (no dedicated primitive-basis trial). |
| `native-only` | Native kernel or modifier; documented; not yet shown derivable in a trial. |
| `trial-linked` | Covered by a runnable trial under this directory (link in **Trial** column). |
| `open` | Minimality or full-word semantics (extra valences, dtypes, empty cases) still open in PRIMITIVE-BASIS. |

**Valence**: `M` monad, `D` dyad, `MD` ambivalent, `—` modifier/conjunction/adverb, `API` typed `mojj` export without a phrase word.

---

## Selectors and cap

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `identity` | MD | native-only | Monad identity; dyad right argument ([SYNTAX](../../../docs/SYNTAX.md)). |
| `left` | MD | trial-linked | Projection; used in [boolean.mojj](boolean.mojj). |
| `right` | MD | trial-linked | Projection; used in [boolean.mojj](boolean.mojj). |
| `cap` | MD | native-only | Left branch of a fork only. |

## Core arithmetic

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `plus` | MD | trial-linked | Dyad addition; monad identity — [arithmetic.mojj](arithmetic.mojj), [increment.mojj](increment.mojj), [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj), [fliplr.mojj](fliplr.mojj), [flipud.mojj](flipud.mojj), [flip-rank2-all.mojj](flip-rank2-all.mojj). |
| `minus` | MD | trial-linked | Monad negate; dyad subtract — [fliplr.mojj](fliplr.mojj), [flipud.mojj](flipud.mojj), [reverse-1d.mojj](reverse-1d.mojj), [reverse-2d.mojj](reverse-2d.mojj). |
| `times` | MD | trial-linked | Monad sign; dyad multiply — [arithmetic.mojj](arithmetic.mojj), [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj), [fliplr.mojj](fliplr.mojj), [flipud.mojj](flipud.mojj), [flip-rank2-all.mojj](flip-rank2-all.mojj). |
| `divide` | MD | trial-linked | Monad reciprocal; dyad Float64 division — [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj), [fliplr.mojj](fliplr.mojj), [flipud.mojj](flipud.mojj), [flip-rank2-all.mojj](flip-rank2-all.mojj). |
| `square` | MD | trial-linked | Monad square; dyad NAND — [arithmetic.mojj](arithmetic.mojj), [boolean.mojj](boolean.mojj). |
| `double` | MD | trial-linked | Monad double; dyad NOR — [arithmetic.mojj](arithmetic.mojj), [boolean.mojj](boolean.mojj). |
| `sqrt` | MD | trial-linked | Positive scalar square root via exponent 0.5 — [scalar-derivations.mojj](scalar-derivations.mojj); dyad principal real nth root. |

## Comparisons and Boolean dyads

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `equal` | D | trial-linked | Elementwise equality; neither direction is `less` on the integer cases — [scalar-derivations.mojj](scalar-derivations.mojj). |
| `unequal` | D | trial-linked | Elementwise inequality via `complement of equal` — [scalar-derivations.mojj](scalar-derivations.mojj). |
| `less` | D | trial-linked | Integer/bit order — basis for gates in [boolean.mojj](boolean.mojj). |
| `greater` | D | trial-linked | Elementwise greater-than via `less reflex` — [scalar-derivations.mojj](scalar-derivations.mojj). |
| `less_equal` | MD | trial-linked | Monad decrement via `minus bind 1` on success — [scalar-derivations.mojj](scalar-derivations.mojj); integer overflow reports `decrement`, not `subtraction`. Dyad at-most. |
| `greater_equal` | MD | trial-linked | Monad increment; dyad at-least. Scalar increment is `plus bind 1` on success; integer overflow reports `increment`, not `addition` — [increment.mojj](increment.mojj). |
| `match` | MD | trial-linked | Dyad whole-array match, compared with `equal` on scalar integers — [scalar-derivations.mojj](scalar-derivations.mojj); monad `halve`. |
| `halve` | M | trial-linked | Float64 half — [arithmetic.mojj](arithmetic.mojj). |
| `complement` | M | trial-linked | One minus (bit negation on domain) — [boolean.mojj](boolean.mojj). |
| `and` | D | trial-linked | Boolean AND — [boolean.mojj](boolean.mojj). |
| `or` | D | trial-linked | Boolean OR — [boolean.mojj](boolean.mojj). |
| `nand` | D | trial-linked | Alias dyad of `square` on bits — [boolean.mojj](boolean.mojj). |
| `nor` | D | trial-linked | Alias dyad of `double` on bits — [boolean.mojj](boolean.mojj). |

## Extrema, magnitude, exponentials (J verbs)

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `floor` | MD | trial-linked | Monad floor; dyad minimum — [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj), [fliplr.mojj](fliplr.mojj), [flipud.mojj](flipud.mojj), [flip-rank2-all.mojj](flip-rank2-all.mojj), [arithmetic.mojj](arithmetic.mojj). |
| `ceiling` | MD | trial-linked | Monad ceiling; dyad maximum — [arithmetic.mojj](arithmetic.mojj). |
| `abs` | MD | trial-linked | Monadic magnitude via `negate maximum right` on a negative integer — [scalar-derivations.mojj](scalar-derivations.mojj); dyad residue. |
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
| `tally` | MD | trial-linked | Monad leading count — [tally.mojj](tally.mojj), [reverse-1d.mojj](reverse-1d.mojj); needs capability outside SPUC — [shape-lower-bound.md](shape-lower-bound.md); dyad copy/filter native. |

## Modifiers and composition

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `of` | — | native-only | Whole-result composition (`@:`). |
| `atop` | — | native-only | Composition at right verb ranks (`@`). |
| `insert` | — | trial-linked | Right-grouped `/` — site grid in [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj), [fliplr.mojj](fliplr.mojj), [flipud.mojj](flipud.mojj), [flip-rank2-all.mojj](flip-rank2-all.mojj). |
| `bind` | — | trial-linked | `&` — [tally.mojj](tally.mojj), [arithmetic.mojj](arithmetic.mojj). |
| `reflex` | — | trial-linked | `~` — [arithmetic.mojj](arithmetic.mojj). |
| `repeat` | — | native-only | `^:` fixed repeat count. |
| `rank` | — | native-only | `"` cell ranks. |
| `axis` | — | native-only | Dimension selector for supported array verbs. |
| `flood` | — | native-only | Priority region growth conjunction. |
| `prefix` | — | native-only | `\` prefixes / windows. |
| `suffix` | — | native-only | `\.` suffixes / window complements. |

## Shape and construction

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `shape` | MD | trial-linked | Monad shape; dyad reshape — [tally.mojj](tally.mojj), [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj), [fliplr.mojj](fliplr.mojj), [flipud.mojj](flipud.mojj), [flip-rank2-all.mojj](flip-rank2-all.mojj), [reverse-1d.mojj](reverse-1d.mojj), [reverse-2d.mojj](reverse-2d.mojj); sufficiency for tally — [shape-lower-bound.md](shape-lower-bound.md). |
| `reshape` | D | trial-linked | Dyad arm of `$` — [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj), [fliplr.mojj](fliplr.mojj), [flipud.mojj](flipud.mojj), [flip-rank2-all.mojj](flip-rank2-all.mojj), [reverse-1d.mojj](reverse-1d.mojj), [reverse-2d.mojj](reverse-2d.mojj). |
| `iota` | M | trial-linked | Integer index grid — [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj), [fliplr.mojj](fliplr.mojj), [flipud.mojj](flipud.mojj), [flip-rank2-all.mojj](flip-rank2-all.mojj), [reverse-1d.mojj](reverse-1d.mojj), [reverse-2d.mojj](reverse-2d.mojj). |
| `ravel` | MD | trial-linked | Monad ravel; dyad append — [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj), [fliplr.mojj](fliplr.mojj), [flipud.mojj](flipud.mojj), [flip-rank2-all.mojj](flip-rank2-all.mojj), [reverse-1d.mojj](reverse-1d.mojj), [reverse-2d.mojj](reverse-2d.mojj), [reindex.mojo](reindex.mojo). |
| `append` | D | trial-linked | Dyad `,` — [tally.mojj](tally.mojj). |
| `stitch` | MD | native-only | Table / stitch dyad; rank>2 transpose variants in [README](README.md). |
| `laminate` | MD | native-only | Leading-axis laminate `,:`. |

## Indexing, slice, reorder (J array)

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `gather` | D | trial-linked | Gather by index — [reindex.mojo](reindex.mojo), [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj), [fliplr.mojj](fliplr.mojj), [flipud.mojj](flipud.mojj), [flip-rank2-all.mojj](flip-rank2-all.mojj), [swapaxes-rank2.mojj](swapaxes-rank2.mojj), [reverse-1d.mojj](reverse-1d.mojj), [reverse-2d.mojj](reverse-2d.mojj). |
| `head` | MD | trial-linked | Take head / `{.` — [tally.mojj](tally.mojj), [flipud.mojj](flipud.mojj), [transpose-rank3.mojj](transpose-rank3.mojj). |
| `tail` | M | trial-linked | Tail item — [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj), [fliplr.mojj](fliplr.mojj), [flipud.mojj](flipud.mojj), [flip-rank2-all.mojj](flip-rank2-all.mojj). |
| `drop` | MD | native-only | Behead / drop leading. |
| `curtail` | D | native-only | Drop trailing. |
| `reverse` | MD | trial-linked | Monad reverse; dyad rotate — [transpose.mojj](transpose.mojj), [reverse-1d.mojj](reverse-1d.mojj), [reverse-2d.mojj](reverse-2d.mojj). |
| `transpose` | MD | trial-linked | J `|:` — [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj); separate from `numpy_transpose`. |

## Dense linear algebra

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `diagonal` | M | native-only | Main diagonal vector ([SYNTAX](../../../docs/SYNTAX.md)). |
| `matmul` | D | native-only | Float64 matrix product; backend-dependent bits keep it outside the phrase basis — [matmul-open.md](matmul-open.md). |
| `solve` | D | native-only | Linear solve `A x = b`. |
| `matmul_native` | API | native-only | Explicit portable matmul kernel export. |
| `load_openblas_matmul` | API | native-only | Optional OpenBLAS provider. |

## NumPy-style binary (broadcast)

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `numpy_add` | D | native-only | Elementwise add with trailing broadcast. |
| `numpy_subtract` | D | native-only | Elementwise subtract. |
| `numpy_multiply` | D | native-only | Elementwise multiply. |
| `numpy_divide` | D | native-only | Elementwise divide. |
| `numpy_maximum` | D | native-only | Elementwise maximum (Float64). |
| `numpy_minimum` | D | native-only | Elementwise minimum (Float64). |
| `numpy_copysign` | D | native-only | Copy sign bit. |
| `numpy_arctan2` | D | native-only | Two-argument arctangent. |
| `numpy_hypot` | D | native-only | Hypotenuse. |
| `numpy_logaddexp` | D | native-only | Stable log(exp x + exp y). |
| `numpy_nextafter` | D | native-only | Next representable float. |
| `numpy_fmod` | D | native-only | Floating remainder. |
| `numpy_heaviside` | D | native-only | Heaviside step. |
| `numpy_power` | D | native-only | Elementwise power (NumPy semantics). |
| `scipy_special_rel_entr` | D | native-only | Relative entropy term. |
| `scipy_special_xlogy` | D | native-only | x log y. |
| `scipy_special_xlog1py` | D | native-only | x log(1 + y). |

## NumPy-style unary (phrase words)

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `numpy_absolute` | M | native-only | \|x\| elementwise. |
| `numpy_sqrt` | M | native-only | Square root. |
| `numpy_square` | M | trial-linked | Same monad idea as J `square` on floats — [arithmetic.mojj](arithmetic.mojj). |
| `numpy_exp` | M | native-only | Exponential. |
| `numpy_expm1` | M | native-only | exp(x) − 1. |
| `numpy_log` | M | native-only | Natural log. |
| `numpy_log1p` | M | native-only | log(1 + x). |
| `numpy_log2` | M | native-only | Base-2 log. |
| `numpy_log10` | M | native-only | Base-10 log. |
| `numpy_exp2` | M | native-only | 2**x. |
| `numpy_sin` | M | native-only | Sine. |
| `numpy_cos` | M | native-only | Cosine. |
| `numpy_tan` | M | native-only | Tangent. |
| `numpy_sinh` | M | native-only | Hyperbolic sine. |
| `numpy_cosh` | M | native-only | Hyperbolic cosine. |
| `numpy_tanh` | M | native-only | Hyperbolic tangent. |
| `numpy_arcsin` | M | native-only | Arcsine. |
| `numpy_arccos` | M | native-only | Arccosine. |
| `numpy_arctan` | M | native-only | Arctangent. |
| `numpy_asinh` | M | native-only | Inverse hyperbolic sine. |
| `numpy_acosh` | M | native-only | Inverse hyperbolic cosine. |
| `numpy_atanh` | M | native-only | Inverse hyperbolic tangent. |
| `numpy_sign` | M | native-only | Signum. |
| `numpy_floor` | M | native-only | Floor. |
| `numpy_ceil` | M | native-only | Ceiling. |
| `numpy_trunc` | M | native-only | Truncate toward zero. |
| `numpy_rint` | M | native-only | Round to even. |
| `numpy_cbrt` | M | native-only | Cube root. |
| `numpy_reciprocal` | M | native-only | 1/x. |
| `numpy_negative` | M | native-only | Unary minus. |
| `numpy_positive` | M | native-only | Unary plus. |
| `numpy_deg2rad` | M | native-only | Degrees to radians. |
| `numpy_rad2deg` | M | native-only | Radians to degrees. |
| `numpy_sinc` | M | native-only | Normalized sinc. |
| `numpy_spacing` | M | native-only | Distance to next float. |
| `numpy_nan_to_num` | M | native-only | Replace NaN/inf per NumPy rules. |
| `numpy_angle` | M | native-only | Complex angle (real-only storage today). |
| `numpy_conjugate` | M | native-only | Conjugate (real passthrough). |
| `numpy_real` | M | native-only | Real part view. |
| `numpy_imag` | M | native-only | Imaginary part (zero for real storage). |
| `numpy_i0` | M | native-only | Modified Bessel I0. |
| `scipy_special_expit` | M | native-only | Logistic sigmoid. |
| `scipy_special_log_expit` | M | native-only | Log of sigmoid. |
| `scipy_special_logit` | M | native-only | Log odds. |
| `scipy_special_erf` | M | native-only | Error function. |
| `scipy_special_erfc` | M | native-only | Complementary error function. |
| `scipy_special_ndtr` | M | native-only | Normal CDF. |
| `scipy_special_exprel` | M | native-only | (exp x − 1) / x. |
| `scipy_special_softplus` | M | native-only | log(1 + exp x). |
| `scipy_special_entr` | M | native-only | −x log x entropy term. |
| `scipy_special_i0` | M | native-only | Unscaled I0. |
| `scipy_special_i0e` | M | native-only | Scaled I0e. |
| `scipy_special_i1` | M | native-only | Modified Bessel I1. |
| `scipy_special_i1e` | M | native-only | Scaled I1e. |
| `scipy_special_cbrt` | M | native-only | SciPy cube root kernel. |
| `scipy_special_log1p` | M | native-only | SciPy log1p kernel. |

## NumPy-style axis reductions and scans

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `numpy_sum` | M | native-only | Whole-array or `axis` sum. |
| `numpy_mean` | M | native-only | Mean reduction. |
| `numpy_prod` | M | native-only | Product reduction. |
| `numpy_diff` | M | native-only | First differences along last or selected axis. |
| `numpy_cumsum` | M | native-only | Inclusive prefix sum. |
| `numpy_cumprod` | M | native-only | Inclusive prefix product. |
| `numpy_min` | M | native-only | Minimum reduction. |
| `numpy_max` | M | native-only | Maximum reduction. |
| `numpy_var` | M | native-only | Variance (two-pass). |
| `numpy_std` | M | native-only | Standard deviation. |
| `numpy_nanmin` | M | native-only | Min skipping NaN. |
| `numpy_nanmax` | M | native-only | Max skipping NaN. |
| `numpy_nansum` | M | native-only | Sum with NaN → 0. |
| `numpy_nanmean` | M | native-only | Mean over non-NaN count. |
| `numpy_nanprod` | M | native-only | Product skipping NaN. |
| `numpy_ptp` | M | native-only | Peak-to-peak (max − min). |
| `numpy_argmin` | M | native-only | Index of minimum. |
| `numpy_argmax` | M | native-only | Index of maximum. |
| `numpy_any` | M | native-only | Logical any reduction. |
| `numpy_all` | M | native-only | Logical all reduction. |
| `numpy_count_nonzero` | M | native-only | Count of nonzero atoms. |
| `numpy_average` | M | native-only | Weighted/unweighted mean. |

## Boolean predicates (elementwise)

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `numpy_isfinite` | M | native-only | Finite test mask. |
| `numpy_isinf` | M | native-only | Infinity test mask. |
| `numpy_isnan` | M | native-only | NaN test mask. |
| `numpy_signbit` | M | native-only | Sign bit mask. |
| `numpy_isposinf` | M | native-only | +inf test. |
| `numpy_isneginf` | M | native-only | −inf test. |
| `numpy_logical_not` | M | native-only | Logical not on arrays. |

## Axis permutation and flip

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `numpy_transpose` | M | trial-linked | Rank-2 and rank-3 full axis reverse — [transpose.mojj](transpose.mojj), [transpose-rank3.mojj](transpose-rank3.mojj); J `|:` on same trials. |
| `numpy_swapaxes` | API | trial-linked | Rank-2 axes `(0,1)` — [swapaxes-rank2.mojj](swapaxes-rank2.mojj), [swapaxes-rank2-compose.mojj](swapaxes-rank2-compose.mojj); typed export. |
| `numpy_moveaxis` | API | trial-linked | Rank-2 axes `0`↔`1` phrase — [moveaxis-rank2.mojj](moveaxis-rank2.mojj), [swapaxes-rank2.mojj](swapaxes-rank2.mojj); typed export unchanged. |
| `numpy_flip` | M | trial-linked | Rank-2 reverse all axes — [flip-rank2-all.mojj](flip-rank2-all.mojj), [flip-rank2-compose.mojj](flip-rank2-compose.mojj). |
| `numpy_flipud` | M | trial-linked | Rank-2 axis 0 — [flipud.mojj](flipud.mojj), [reverse-2d.mojj](reverse-2d.mojj) (J `|.` leading-axis mirror). |
| `numpy_fliplr` | M | trial-linked | Rank-2 axis 1 — [fliplr.mojj](fliplr.mojj); composition witness [rot90.mojj](rot90.mojj) with `numpy_transpose`. |

## Sort, take, search

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `numpy_sort` | M | native-only | Stable ascending sort. |
| `numpy_argsort` | M | native-only | Stable sort indices. |
| `numpy_take` | D | trial-linked | Flat gather — [reindex.mojo](reindex.mojo). |
| `numpy_take_along_axis` | D | native-only | Lane-wise gather. |
| `numpy_searchsorted` | D | native-only | Binary search insertion indices. |

## Signal, interp, join, where

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `numpy_convolve` | D | native-only | 1-D full convolution. |
| `numpy_correlate` | D | native-only | 1-D correlation (valid default). |
| `numpy_gradient` | M | native-only | 1-D derivative samples. |
| `numpy_interp` | API | native-only | 1-D linear interpolation (typed). |
| `numpy_where` | API | native-only | Ternary select (typed). |
| `numpy_concatenate` | API | native-only | Join along axis (typed). |
| `numpy_stack` | API | native-only | Stack with new axis (typed). |

## Integration and normalization

| Word | Valence | Status | Trial / note |
| --- | --- | --- | --- |
| `numpy_trapezoid` | M | native-only | Trapezoidal integral along axis. |
| `scipy_integrate_trapezoid` | M | native-only | Same kernel as `numpy_trapezoid`. |
| `scipy_integrate_cumulative_trapezoid` | M | native-only | Cumulative trapezoid. |
| `scipy_integrate_simpson` | M | native-only | Simpson rule on uniform grid. |
| `scipy_special_logsumexp` | M | native-only | Log-sum-exp reduction. |
| `scipy_special_softmax` | M | native-only | Softmax probabilities. |
| `scipy_special_log_softmax` | M | native-only | Log-softmax. |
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
| Ambivalent public verbs (`square`, `tally`, …) | — | trial-linked | [ambivalent-verbs-ledger.md](ambivalent-verbs-ledger.md) — per-valence coverage ledger; dyad gaps listed ([backlog](derivation-backlog.md#ambivalent-public-verbs)). |
| Upstream NumPy/SciPy census | — | native-only | [scientific.csv](../../../docs/inventory/scientific.csv) — porting fit, not phrase inventory. |