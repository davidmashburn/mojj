# Generated phrase target/leaf ledger

Rebuild with `python3 tests/trials/primitive-basis/phrase-ledger/ledger.py --write`.
Read [README.md](../README.md) for scope, equivalence, evidence and limits. Minimality and
semantic independence remain open. The proposal includes all regular recorded
witnesses and their rank adapters, including alternative recipes for the same target.

## Reconciled counts

| Census | Count |
| --- | ---: |
| scientific_spellings | 121 |
| ordinary_word_candidates | 95 |
| accepted_verb_modifier_spellings | 261 |
| primitive_verb_identities | 162 |
| primitive_verb_spellings | 230 |
| primitive_verb_targets | 190 |
| modifier_schemas | 13 |
| modifier_spellings | 26 |
| modifier_targets | 23 |
| sugar_spellings | 5 |
| sugar_targets | 7 |
| target_rows | 220 |
| baseline_leaves | 205 |
| withheld_targets | 8 |
| retained_without_recipe_literals | 197 |
| proposal_leaves | 201 |
| unresolved_value_targets | 8 |
| unresolved_proposal_targets | 10 |

## Recorded recipes

| Recipe | Target | Form | Reach | Evidence | Body leaves | Adapter leaves | Total |
| --- | --- | --- | --- | --- | ---: | ---: | ---: |
| square-reflex | SQUARE/M | callable | direct-call | source-argument-and-fixtures | 1 | 0 | 1 |
| square-atomic | SQUARE/M | callable | monadic-contexts | source-argument-and-fixtures | 2 | 0 | 2 |
| double-reflex | DOUBLE/M | callable | direct-call | source-argument-and-fixtures | 1 | 0 | 1 |
| double-atomic | DOUBLE/M | callable | monadic-contexts | source-argument-and-fixtures | 2 | 0 | 2 |
| leading-count | TALLY/M | callable | direct-call | fixture-only | 4 | 0 | 4 |
| count-vector-copy | TALLY/D | callable | direct-call | fixture-only | 7 | 0 | 7 |
| transpose-gather | TRANSPOSE/M | staged | staged-direct | fixture-only | 13 | 0 | 13 |
| transpose-take | TRANSPOSE/M | staged | staged-direct | fixture-only | 12 | 0 | 12 |
| nand-via-and | SQUARE/D | callable | direct-call | source-argument-and-fixtures | 2 | 0 | 2 |
| nor-via-or | DOUBLE/D | callable | direct-call | source-argument-and-fixtures | 2 | 0 | 2 |
| leading-count-no-append | TALLY/M | callable | monadic-contexts | source-argument-and-fixtures | 5 | 0 | 5 |
| mean-from-leading-count | mean/M | callable | monadic-contexts | source-argument-and-fixtures | 7 | 0 | 7 |
| checked-copy | TALLY/D | staged | staged-cell | source-argument-and-fixtures | 25 | 2 | 27 |
| mean-from-checked-copy | mean/D | staged | staged-cell | fixture-only | 27 | 2 | 29 |
| checked-copy-constructed-zero | TALLY/D | staged | staged-cell | source-argument-and-fixtures | 24 | 2 | 26 |
| mean-from-checked-copy-constructed-zero | mean/D | staged | staged-cell | fixture-only | 26 | 2 | 28 |
| copy-uniform-assembly | TALLY/D | callable | direct-call | source-argument-and-fixtures | 12 | 0 | 12 |
| mean-from-bounded-denominator | mean/D | staged | staged-cell | source-argument-and-fixtures | 25 | 2 | 27 |
| mean-from-bounded-denominator-constructed-zero | mean/D | staged | staged-cell | source-argument-and-fixtures | 25 | 2 | 27 |
| transpose-numpy-alias | TRANSPOSE/M | callable | direct-call | fixture-only | 1 | 0 | 1 |
| transpose-packed | TRANSPOSE/M | staged | staged-direct | source-argument-and-fixtures | 16 | 0 | 16 |
| transpose-gather-monad | TRANSPOSE/M | staged | staged-direct | source-argument-and-fixtures | 21 | 0 | 21 |
| transpose-gather-dyad | TRANSPOSE/D | staged | staged-cell | source-argument-and-fixtures | 24 | 2 | 26 |
| fixed-axis-flipud | NUMPY_FLIPUD/M | callable | monadic-contexts | source-argument-and-fixtures | 3 | 0 | 3 |
| fixed-axis-fliplr | NUMPY_FLIPLR/M | callable | monadic-contexts | source-argument-and-fixtures | 3 | 0 | 3 |
| conjugate-via-real | numpy_conjugate/M | callable | monadic-contexts | source-argument-and-fixtures | 1 | 0 | 1 |
| greater-via-reflected-less | GREATER/D | callable | direct-call | source-argument-and-fixtures | 1 | 0 | 1 |
| greater-equal-via-reflected-less-equal | GREATER_EQUAL/D | callable | direct-call | source-argument-and-fixtures | 1 | 0 | 1 |
| greater-named-reflection | GREATER/D | callable | named-dyadic-arm | source-argument-and-fixtures | 1 | 0 | 1 |
| greater-equal-named-reflection | GREATER_EQUAL/D | callable | named-dyadic-arm | source-argument-and-fixtures | 1 | 0 | 1 |

Rank adapter counts bill the parsed rank schema and control literal. Typed wrappers apply those ranks around the staged cell bodies.

| Recipe group | Union size |
| --- | ---: |
| gather+tally | 16 |
| take+tally | 15 |
| arithmetic-direct | 5 |
| arithmetic-atomic-monads | 3 |
| reflected-comparison-dyads | 2 |

## Conditional named delegation

The native fixed-axis helpers delegate to the same retained axis kernel. The two Float64 identity words use the same unary evaluation hooks. The comparison adapters swap atoms after public agreement and keep both public verb shells. Each profile assumes preservation of public identity and behavior.

| Population | Delegations off | Fixed-axis pair | Flips and conjugate | Reflected pair only | All five |
| --- | ---: | ---: | ---: | ---: | ---: |
| baseline | 205 | 204 | 203 | 203 | 201 |
| without_recipe_literals | 197 | 196 | 195 | 195 | 193 |
| expanded | 201 | 199 | 198 | 199 | 196 |

## NumPy average comparison controls

These parser bills accompany native value and admission counterexamples. The controls do not contribute leaves to any proposal.

| Expression | Valence | Billed leaves or admission |
| --- | --- | --- |
| `numpy.average` | M | `NUMPY_AVERAGE/M` |
| `numpy.average` | D | `NUMPY_AVERAGE/D` |
| `numpy.mean` | M | `NUMPY_MEAN/M` |
| `numpy.mean` | D | Unsupported valence NUMPY_MEAN/D |
| `numpy.average axis 0` | M | `NUMPY_AVERAGE/M`, `literal/Bool/scalar/0`, `modifier/AXIS/M` |
| `numpy.average axis 0` | D | `NUMPY_AVERAGE/D`, `literal/Bool/scalar/0`, `modifier/AXIS/D` |
| `numpy.mean axis 0` | M | `NUMPY_MEAN/M`, `literal/Bool/scalar/0`, `modifier/AXIS/M` |
| `numpy.mean axis 0` | D | Unsupported valence NUMPY_MEAN/D |
| `numpy.average axis _1` | M | `NUMPY_AVERAGE/M`, `literal/Int64/scalar/-1`, `modifier/AXIS/M` |
| `numpy.average axis _1` | D | `NUMPY_AVERAGE/D`, `literal/Int64/scalar/-1`, `modifier/AXIS/D` |
| `numpy.mean axis _1` | M | `NUMPY_MEAN/M`, `literal/Int64/scalar/-1`, `modifier/AXIS/M` |
| `numpy.mean axis _1` | D | Unsupported valence NUMPY_MEAN/D |
| `(numpy.average axis _1) rank 2` | M | `NUMPY_AVERAGE/M`, `literal/Int64/scalar/-1`, `literal/Int64/scalar/2`, `modifier/AXIS/M`, `modifier/RANK/M` |
| `(numpy.average axis _1) rank 2` | D | `NUMPY_AVERAGE/D`, `literal/Int64/scalar/-1`, `literal/Int64/scalar/2`, `modifier/AXIS/D`, `modifier/RANK/D` |
| `(numpy.mean axis _1) rank 2` | M | `NUMPY_MEAN/M`, `literal/Int64/scalar/-1`, `literal/Int64/scalar/2`, `modifier/AXIS/M`, `modifier/RANK/M` |
| `(numpy.mean axis _1) rank 2` | D | Unsupported valence NUMPY_MEAN/D |

## Every canonical target

`proposal` withholds both arms of square, double, tally and transpose.
A bounded substitution remains an unresolved whole-domain target. Literal families
and operand-parameterized modifier schemas are not finite enumerations of phrases.

| Target | Spellings | Baseline | Proposal | Value proposal | Recipe |
| --- | --- | --- | --- | --- | --- |
| AND/D | `*.`, `and` | retained | retained | retained |  |
| CEILING_MAX/M | `>.`, `ceil`, `ceiling`, `max`, `maximum` | retained | retained | retained |  |
| CEILING_MAX/D | `>.`, `ceil`, `ceiling`, `max`, `maximum` | retained | retained | retained |  |
| CIRCLE/M | `circle`, `o.` | retained | retained | retained |  |
| CIRCLE/D | `circle`, `o.` | retained | retained | retained |  |
| COMPLEMENT/M | `-.`, `complement`, `not` | retained | retained | retained |  |
| CURTAIL/M | `curtail`, `}:` | retained | retained | retained |  |
| DIAGONAL/M | `diagonal` | retained | retained | retained |  |
| DIVIDE/M | `%`, `divide` | retained | retained | retained |  |
| DIVIDE/D | `%`, `divide` | retained | retained | retained |  |
| DOUBLE/M | `+:`, `double`, `nor` | retained | bounded-substitution | bounded-substitution | double-reflex, double-atomic |
| DOUBLE/D | `+:`, `double`, `nor` | retained | bounded-substitution | bounded-substitution | nor-via-or |
| DROP/M | `behead`, `drop`, `}.` | retained | retained | retained |  |
| DROP/D | `behead`, `drop`, `}.` | retained | retained | retained |  |
| EQUAL/D | `=`, `eq`, `equal` | retained | retained | retained |  |
| FLOOR_MIN/M | `<.`, `floor`, `min`, `minimum` | retained | retained | retained |  |
| FLOOR_MIN/D | `<.`, `floor`, `min`, `minimum` | retained | retained | retained |  |
| GATHER/D | `gather`, `{` | retained | retained | retained |  |
| GREATER/D | `>`, `greater`, `gt` | retained | retained | retained | greater-via-reflected-less, greater-named-reflection |
| GREATER_EQUAL/M | `>:`, `ge`, `greater_equal`, `increment` | retained | retained | retained |  |
| GREATER_EQUAL/D | `>:`, `ge`, `greater_equal`, `increment` | retained | retained | retained | greater-equal-via-reflected-less-equal, greater-equal-named-reflection |
| HEAD/M | `head`, `take`, `{.` | retained | retained | retained |  |
| HEAD/D | `head`, `take`, `{.` | retained | retained | retained |  |
| IOTA/M | `i.`, `iota` | retained | retained | retained |  |
| LAMINATE/M | `,:`, `laminate` | retained | retained | retained |  |
| LAMINATE/D | `,:`, `laminate` | retained | retained | retained |  |
| LEFT/M | `[`, `left` | free-wiring | free-wiring | free-wiring |  |
| LEFT/D | `[`, `left` | free-wiring | free-wiring | free-wiring |  |
| LESS/D | `<`, `less`, `lt` | retained | retained | retained |  |
| LESS_EQUAL/M | `<:`, `decrement`, `le`, `less_equal` | retained | retained | retained |  |
| LESS_EQUAL/D | `<:`, `decrement`, `le`, `less_equal` | retained | retained | retained |  |
| LOGARITHM/M | `^.`, `log`, `logarithm` | retained | retained | retained |  |
| LOGARITHM/D | `^.`, `log`, `logarithm` | retained | retained | retained |  |
| MAGNITUDE_RESIDUE/M | `abs`, `residue`, `&#124;` | retained | retained | retained |  |
| MAGNITUDE_RESIDUE/D | `abs`, `residue`, `&#124;` | retained | retained | retained |  |
| MATCH_HALVE/M | `-:`, `halve`, `match` | retained | retained | retained |  |
| MATCH_HALVE/D | `-:`, `halve`, `match` | retained | retained | retained |  |
| MATMUL/D | `matmul` | retained | retained | retained |  |
| MINUS/M | `-`, `minus`, `negate` | retained | retained | retained |  |
| MINUS/D | `-`, `minus`, `negate` | retained | retained | retained |  |
| NUMPY_ADD/D | `numpy.add` | retained | retained | retained |  |
| NUMPY_ARGSORT/M | `numpy.argsort` | retained | retained | retained |  |
| NUMPY_AVERAGE/M | `numpy.average` | retained | retained | retained |  |
| NUMPY_AVERAGE/D | `numpy.average` | retained | retained | retained |  |
| NUMPY_CONVOLVE/D | `numpy.convolve` | retained | retained | retained |  |
| NUMPY_CORRELATE/D | `numpy.correlate` | retained | retained | retained |  |
| NUMPY_CUMPROD/M | `numpy.cumprod` | retained | retained | retained |  |
| NUMPY_CUMSUM/M | `numpy.cumsum` | retained | retained | retained |  |
| NUMPY_DIFF/M | `numpy.diff` | retained | retained | retained |  |
| NUMPY_DIVIDE/D | `numpy.divide` | retained | retained | retained |  |
| NUMPY_FLIP/M | `numpy.flip` | retained | retained | retained |  |
| NUMPY_FLIPLR/M | `numpy.fliplr` | retained | retained | retained | fixed-axis-fliplr |
| NUMPY_FLIPUD/M | `numpy.flipud` | retained | retained | retained | fixed-axis-flipud |
| NUMPY_GRADIENT/M | `numpy.gradient` | retained | retained | retained |  |
| NUMPY_MAX/M | `numpy.max` | retained | retained | retained |  |
| NUMPY_MEAN/M | `numpy.mean` | retained | retained | retained |  |
| NUMPY_MIN/M | `numpy.min` | retained | retained | retained |  |
| NUMPY_MULTIPLY/D | `numpy.multiply` | retained | retained | retained |  |
| NUMPY_PROD/M | `numpy.prod` | retained | retained | retained |  |
| NUMPY_SEARCHSORTED/D | `numpy.searchsorted` | retained | retained | retained |  |
| NUMPY_SORT/M | `numpy.sort` | retained | retained | retained |  |
| NUMPY_STD/M | `numpy.std` | retained | retained | retained |  |
| NUMPY_SUBTRACT/D | `numpy.subtract` | retained | retained | retained |  |
| NUMPY_SUM/M | `numpy.sum` | retained | retained | retained |  |
| NUMPY_TAKE/D | `numpy.take` | retained | retained | retained |  |
| NUMPY_TAKE_ALONG_AXIS/D | `numpy.take_along_axis` | retained | retained | retained |  |
| NUMPY_TRANSPOSE/M | `numpy.transpose` | retained | retained | retained |  |
| NUMPY_TRAPEZOID/M | `numpy.trapezoid` | retained | retained | retained |  |
| NUMPY_VAR/M | `numpy.var` | retained | retained | retained |  |
| OR/D | `+.`, `or` | retained | retained | retained |  |
| PLUS/M | `+`, `plus` | retained | retained | retained |  |
| PLUS/D | `+`, `plus` | retained | retained | retained |  |
| POWER/M | `^`, `pow`, `power` | retained | retained | retained |  |
| POWER/D | `^`, `pow`, `power` | retained | retained | retained |  |
| RAVEL_APPEND/M | `,`, `append`, `ravel` | retained | retained | retained |  |
| RAVEL_APPEND/D | `,`, `append`, `ravel` | retained | retained | retained |  |
| REVERSE_ROTATE/M | `reverse`, `rotate`, `&#124;.` | retained | retained | retained |  |
| REVERSE_ROTATE/D | `reverse`, `rotate`, `&#124;.` | retained | retained | retained |  |
| RIGHT/M | `]`, `identity`, `right` | free-wiring | free-wiring | free-wiring |  |
| RIGHT/D | `]`, `identity`, `right` | free-wiring | free-wiring | free-wiring |  |
| SCIPY_INTEGRATE_CUMULATIVE_TRAPEZOID/M | `scipy.integrate.cumulative_trapezoid` | retained | retained | retained |  |
| SCIPY_INTEGRATE_SIMPSON/M | `scipy.integrate.simpson` | retained | retained | retained |  |
| SCIPY_INTEGRATE_TRAPEZOID/M | `scipy.integrate.trapezoid` | retained | retained | retained |  |
| SCIPY_SPECIAL_LOGSUMEXP/M | `scipy.special.logsumexp` | retained | retained | retained |  |
| SCIPY_SPECIAL_LOG_SOFTMAX/M | `scipy.special.log_softmax` | retained | retained | retained |  |
| SCIPY_SPECIAL_SOFTMAX/M | `scipy.special.softmax` | retained | retained | retained |  |
| SHAPE_RESHAPE/M | `$`, `reshape`, `shape` | retained | retained | retained |  |
| SHAPE_RESHAPE/D | `$`, `reshape`, `shape` | retained | retained | retained |  |
| SOLVE/D | `solve` | retained | retained | retained |  |
| SQRT/M | `%:`, `root`, `sqrt` | retained | retained | retained |  |
| SQRT/D | `%:`, `root`, `sqrt` | retained | retained | retained |  |
| SQUARE/M | `*:`, `nand`, `square` | retained | bounded-substitution | bounded-substitution | square-reflex, square-atomic |
| SQUARE/D | `*:`, `nand`, `square` | retained | bounded-substitution | bounded-substitution | nand-via-and |
| STITCH/M | `,.`, `stitch` | retained | retained | retained |  |
| STITCH/D | `,.`, `stitch` | retained | retained | retained |  |
| TAIL/M | `tail`, `{:` | retained | retained | retained |  |
| TALLY/M | `#`, `copy`, `filter`, `tally` | retained | bounded-substitution | certified-monadic-value | leading-count, leading-count-no-append |
| TALLY/D | `#`, `copy`, `filter`, `tally` | retained | bounded-substitution | bounded-substitution | count-vector-copy, checked-copy, checked-copy-constructed-zero, copy-uniform-assembly |
| TIMES/M | `*`, `times` | retained | retained | retained |  |
| TIMES/D | `*`, `times` | retained | retained | retained |  |
| TRANSPOSE/M | `transpose`, `&#124;:` | retained | bounded-substitution | bounded-substitution | transpose-gather, transpose-take, transpose-numpy-alias, transpose-packed, transpose-gather-monad |
| TRANSPOSE/D | `transpose`, `&#124;:` | retained | bounded-substitution | bounded-substitution | transpose-gather-dyad |
| UNEQUAL/D | `ne`, `unequal`, `~:` | retained | retained | retained |  |
| numpy_absolute/M | `numpy.absolute` | retained | retained | retained |  |
| numpy_acosh/M | `numpy.acosh` | retained | retained | retained |  |
| numpy_all/M | `numpy.all` | retained | retained | retained |  |
| numpy_angle/M | `numpy.angle` | retained | retained | retained |  |
| numpy_any/M | `numpy.any` | retained | retained | retained |  |
| numpy_arccos/M | `numpy.arccos` | retained | retained | retained |  |
| numpy_arcsin/M | `numpy.arcsin` | retained | retained | retained |  |
| numpy_arctan/M | `numpy.arctan` | retained | retained | retained |  |
| numpy_arctan2/D | `numpy.arctan2` | retained | retained | retained |  |
| numpy_argmax/M | `numpy.argmax` | retained | retained | retained |  |
| numpy_argmin/M | `numpy.argmin` | retained | retained | retained |  |
| numpy_asinh/M | `numpy.asinh` | retained | retained | retained |  |
| numpy_atanh/M | `numpy.atanh` | retained | retained | retained |  |
| numpy_cbrt/M | `numpy.cbrt` | retained | retained | retained |  |
| numpy_ceil/M | `numpy.ceil` | retained | retained | retained |  |
| numpy_conjugate/M | `numpy.conjugate` | retained | retained | retained | conjugate-via-real |
| numpy_copysign/D | `numpy.copysign` | retained | retained | retained |  |
| numpy_cos/M | `numpy.cos` | retained | retained | retained |  |
| numpy_cosh/M | `numpy.cosh` | retained | retained | retained |  |
| numpy_count_nonzero/M | `numpy.count_nonzero` | retained | retained | retained |  |
| numpy_deg2rad/M | `numpy.deg2rad` | retained | retained | retained |  |
| numpy_exp/M | `numpy.exp` | retained | retained | retained |  |
| numpy_exp2/M | `numpy.exp2` | retained | retained | retained |  |
| numpy_expm1/M | `numpy.expm1` | retained | retained | retained |  |
| numpy_floor/M | `numpy.floor` | retained | retained | retained |  |
| numpy_fmod/D | `numpy.fmod` | retained | retained | retained |  |
| numpy_heaviside/D | `numpy.heaviside` | retained | retained | retained |  |
| numpy_hypot/D | `numpy.hypot` | retained | retained | retained |  |
| numpy_i0/M | `numpy.i0` | retained | retained | retained |  |
| numpy_imag/M | `numpy.imag` | retained | retained | retained |  |
| numpy_isfinite/M | `numpy.isfinite` | retained | retained | retained |  |
| numpy_isinf/M | `numpy.isinf` | retained | retained | retained |  |
| numpy_isnan/M | `numpy.isnan` | retained | retained | retained |  |
| numpy_isneginf/M | `numpy.isneginf` | retained | retained | retained |  |
| numpy_isposinf/M | `numpy.isposinf` | retained | retained | retained |  |
| numpy_log/M | `numpy.log` | retained | retained | retained |  |
| numpy_log10/M | `numpy.log10` | retained | retained | retained |  |
| numpy_log1p/M | `numpy.log1p` | retained | retained | retained |  |
| numpy_log2/M | `numpy.log2` | retained | retained | retained |  |
| numpy_logaddexp/D | `numpy.logaddexp` | retained | retained | retained |  |
| numpy_logical_not/M | `numpy.logical_not` | retained | retained | retained |  |
| numpy_maximum/D | `numpy.maximum` | retained | retained | retained |  |
| numpy_minimum/D | `numpy.minimum` | retained | retained | retained |  |
| numpy_nan_to_num/M | `numpy.nan_to_num` | retained | retained | retained |  |
| numpy_nanmax/M | `numpy.nanmax` | retained | retained | retained |  |
| numpy_nanmean/M | `numpy.nanmean` | retained | retained | retained |  |
| numpy_nanmin/M | `numpy.nanmin` | retained | retained | retained |  |
| numpy_nanprod/M | `numpy.nanprod` | retained | retained | retained |  |
| numpy_nansum/M | `numpy.nansum` | retained | retained | retained |  |
| numpy_negative/M | `numpy.negative` | retained | retained | retained |  |
| numpy_nextafter/D | `numpy.nextafter` | retained | retained | retained |  |
| numpy_positive/M | `numpy.positive` | retained | retained | retained |  |
| numpy_power/D | `numpy.power` | retained | retained | retained |  |
| numpy_ptp/M | `numpy.ptp` | retained | retained | retained |  |
| numpy_rad2deg/M | `numpy.rad2deg` | retained | retained | retained |  |
| numpy_real/M | `numpy.real` | retained | retained | retained |  |
| numpy_reciprocal/M | `numpy.reciprocal` | retained | retained | retained |  |
| numpy_rint/M | `numpy.rint` | retained | retained | retained |  |
| numpy_sign/M | `numpy.sign` | retained | retained | retained |  |
| numpy_signbit/M | `numpy.signbit` | retained | retained | retained |  |
| numpy_sin/M | `numpy.sin` | retained | retained | retained |  |
| numpy_sinc/M | `numpy.sinc` | retained | retained | retained |  |
| numpy_sinh/M | `numpy.sinh` | retained | retained | retained |  |
| numpy_spacing/M | `numpy.spacing` | retained | retained | retained |  |
| numpy_sqrt/M | `numpy.sqrt` | retained | retained | retained |  |
| numpy_square/M | `numpy.square` | retained | retained | retained |  |
| numpy_tan/M | `numpy.tan` | retained | retained | retained |  |
| numpy_tanh/M | `numpy.tanh` | retained | retained | retained |  |
| numpy_trunc/M | `numpy.trunc` | retained | retained | retained |  |
| scipy_special_cbrt/M | `scipy.special.cbrt` | retained | retained | retained |  |
| scipy_special_entr/M | `scipy.special.entr` | retained | retained | retained |  |
| scipy_special_erf/M | `scipy.special.erf` | retained | retained | retained |  |
| scipy_special_erfc/M | `scipy.special.erfc` | retained | retained | retained |  |
| scipy_special_expit/M | `scipy.special.expit` | retained | retained | retained |  |
| scipy_special_exprel/M | `scipy.special.exprel` | retained | retained | retained |  |
| scipy_special_i0/M | `scipy.special.i0` | retained | retained | retained |  |
| scipy_special_i0e/M | `scipy.special.i0e` | retained | retained | retained |  |
| scipy_special_i1/M | `scipy.special.i1` | retained | retained | retained |  |
| scipy_special_i1e/M | `scipy.special.i1e` | retained | retained | retained |  |
| scipy_special_log1p/M | `scipy.special.log1p` | retained | retained | retained |  |
| scipy_special_log_expit/M | `scipy.special.log_expit` | retained | retained | retained |  |
| scipy_special_logit/M | `scipy.special.logit` | retained | retained | retained |  |
| scipy_special_ndtr/M | `scipy.special.ndtr` | retained | retained | retained |  |
| scipy_special_rel_entr/D | `scipy.special.rel_entr` | retained | retained | retained |  |
| scipy_special_softplus/M | `scipy.special.softplus` | retained | retained | retained |  |
| scipy_special_xlog1py/D | `scipy.special.xlog1py` | retained | retained | retained |  |
| scipy_special_xlogy/D | `scipy.special.xlogy` | retained | retained | retained |  |
| modifier/ATOP/M | `@`, `atop` | retained | retained | retained |  |
| modifier/ATOP/D | `@`, `atop` | retained | retained | retained |  |
| modifier/AXIS/M | `axis` | retained | retained | retained |  |
| modifier/AXIS/D | `axis` | retained | retained | retained |  |
| modifier/BIND/M | `&`, `bind` | free-wiring | free-wiring | free-wiring |  |
| modifier/BIND/D | `&`, `bind` | free-wiring | free-wiring | free-wiring |  |
| modifier/COMPOSE/M | `@:`, `of` | free-wiring | free-wiring | free-wiring |  |
| modifier/COMPOSE/D | `@:`, `of` | free-wiring | free-wiring | free-wiring |  |
| modifier/DERIVATIVE/M | `derivative` | retained | retained | retained |  |
| modifier/DOT/D | `.` | retained | retained | retained |  |
| modifier/FLOOD/D | `flood` | retained | retained | retained |  |
| modifier/INSERT/M | `/`, `insert`, `table` | retained | retained | retained |  |
| modifier/INSERT/D | `/`, `insert`, `table` | retained | retained | retained |  |
| modifier/PREFIX/M | `\`, `infix`, `prefix`, `scan` | retained | retained | retained |  |
| modifier/PREFIX/D | `\`, `infix`, `prefix`, `scan` | retained | retained | retained |  |
| modifier/RANK/M | `"`, `rank` | retained | retained | retained |  |
| modifier/RANK/D | `"`, `rank` | retained | retained | retained |  |
| modifier/REFLEX/M | `reflex`, `~` | free-wiring | free-wiring | free-wiring |  |
| modifier/REFLEX/D | `reflex`, `~` | free-wiring | free-wiring | free-wiring |  |
| modifier/REPEAT/M | `^:`, `repeat` | retained | retained | retained |  |
| modifier/REPEAT/D | `^:`, `repeat` | retained | retained | retained |  |
| modifier/SUFFIX/M | `\.`, `outfix`, `suffix` | retained | retained | retained |  |
| modifier/SUFFIX/D | `\.`, `outfix`, `suffix` | retained | retained | retained |  |
| cos/M | `cos` | syntax-expanded | syntax-expanded | syntax-expanded |  |
| dot/D | `dot` | syntax-expanded | syntax-expanded | syntax-expanded |  |
| mean/M | `mean` | syntax-expanded | bounded-substitution | certified-monadic-value | mean-from-leading-count |
| mean/D | `mean` | syntax-expanded | bounded-substitution | bounded-substitution | mean-from-checked-copy, mean-from-checked-copy-constructed-zero, mean-from-bounded-denominator, mean-from-bounded-denominator-constructed-zero |
| sin/M | `sin` | syntax-expanded | syntax-expanded | syntax-expanded |  |
| sum/M | `sum` | syntax-expanded | syntax-expanded | syntax-expanded |  |
| sum/D | `sum` | syntax-expanded | syntax-expanded | syntax-expanded |  |

## Inventory reconciliation

Inventory MD rows split into arms; repeated spellings coalesce by parser identity.
API rows are outside the phrase target. cap is syntax, not a callable verb.

| Disposition | Rows |
| --- | ---: |
| host-only | 21 |
| matched | 177 |
| signature-differs | 8 |
| syntax-only | 1 |

| Word | Inventory | Parser | Disposition |
| --- | --- | --- | --- |
| cap | MD | syntax | syntax-only |
| halve | M | MD | signature-differs |
| nand | D | MD | signature-differs |
| nor | D | MD | signature-differs |
| residue | D | MD | signature-differs |
| reshape | D | MD | signature-differs |
| append | D | MD | signature-differs |
| curtail | D | M | signature-differs |
| numpy.average | M | MD | signature-differs |

Parser targets absent from inventory: `CURTAIL/M`, `NUMPY_AVERAGE/D`, `modifier/DERIVATIVE/M`, `modifier/DOT/D`.
