# Generated phrase target/leaf ledger

Rebuild with `python3 tests/trials/primitive-basis/phrase-ledger/ledger.py --write`.
Read [README.md](../README.md) for scope, equivalence, evidence and limits. Counts are syntactic,
not a minimum or a semantic independence result.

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
| proposal_leaves | 197 |
| unresolved_proposal_targets | 10 |

## Bounded recipes

| Recipe | Target | Distinct leaves |
| --- | --- | ---: |
| square-reflex | SQUARE/M | 1 |
| double-reflex | DOUBLE/M | 1 |
| leading-count | TALLY/M | 4 |
| count-vector-copy | TALLY/D | 7 |
| transpose-gather | TRANSPOSE/M | 13 |
| transpose-take | TRANSPOSE/M | 12 |

| Pair | Union size |
| --- | ---: |
| gather+tally | 16 |
| take+tally | 15 |

## Every canonical target

`proposal` withholds both arms of square, double, tally and transpose.
A bounded substitution remains an unresolved whole-domain target. Literal families
and operand-parameterized modifier schemas are not finite enumerations of phrases.

| Target | Spellings | Baseline | Proposal | Recipe |
| --- | --- | --- | --- | --- |
| AND/D | `*.`, `and` | retained | retained |  |
| CEILING_MAX/M | `>.`, `ceil`, `ceiling`, `max`, `maximum` | retained | retained |  |
| CEILING_MAX/D | `>.`, `ceil`, `ceiling`, `max`, `maximum` | retained | retained |  |
| CIRCLE/M | `circle`, `o.` | retained | retained |  |
| CIRCLE/D | `circle`, `o.` | retained | retained |  |
| COMPLEMENT/M | `-.`, `complement`, `not` | retained | retained |  |
| CURTAIL/M | `curtail`, `}:` | retained | retained |  |
| DIAGONAL/M | `diagonal` | retained | retained |  |
| DIVIDE/M | `%`, `divide` | retained | retained |  |
| DIVIDE/D | `%`, `divide` | retained | retained |  |
| DOUBLE/M | `+:`, `double`, `nor` | retained | bounded-substitution | double-reflex |
| DOUBLE/D | `+:`, `double`, `nor` | retained | uncovered |  |
| DROP/M | `behead`, `drop`, `}.` | retained | retained |  |
| DROP/D | `behead`, `drop`, `}.` | retained | retained |  |
| EQUAL/D | `=`, `eq`, `equal` | retained | retained |  |
| FLOOR_MIN/M | `<.`, `floor`, `min`, `minimum` | retained | retained |  |
| FLOOR_MIN/D | `<.`, `floor`, `min`, `minimum` | retained | retained |  |
| GATHER/D | `gather`, `{` | retained | retained |  |
| GREATER/D | `>`, `greater`, `gt` | retained | retained |  |
| GREATER_EQUAL/M | `>:`, `ge`, `greater_equal`, `increment` | retained | retained |  |
| GREATER_EQUAL/D | `>:`, `ge`, `greater_equal`, `increment` | retained | retained |  |
| HEAD/M | `head`, `take`, `{.` | retained | retained |  |
| HEAD/D | `head`, `take`, `{.` | retained | retained |  |
| IOTA/M | `i.`, `iota` | retained | retained |  |
| LAMINATE/M | `,:`, `laminate` | retained | retained |  |
| LAMINATE/D | `,:`, `laminate` | retained | retained |  |
| LEFT/M | `[`, `left` | free-wiring | free-wiring |  |
| LEFT/D | `[`, `left` | free-wiring | free-wiring |  |
| LESS/D | `<`, `less`, `lt` | retained | retained |  |
| LESS_EQUAL/M | `<:`, `decrement`, `le`, `less_equal` | retained | retained |  |
| LESS_EQUAL/D | `<:`, `decrement`, `le`, `less_equal` | retained | retained |  |
| LOGARITHM/M | `^.`, `log`, `logarithm` | retained | retained |  |
| LOGARITHM/D | `^.`, `log`, `logarithm` | retained | retained |  |
| MAGNITUDE_RESIDUE/M | `abs`, `residue`, `&#124;` | retained | retained |  |
| MAGNITUDE_RESIDUE/D | `abs`, `residue`, `&#124;` | retained | retained |  |
| MATCH_HALVE/M | `-:`, `halve`, `match` | retained | retained |  |
| MATCH_HALVE/D | `-:`, `halve`, `match` | retained | retained |  |
| MATMUL/D | `matmul` | retained | retained |  |
| MINUS/M | `-`, `minus`, `negate` | retained | retained |  |
| MINUS/D | `-`, `minus`, `negate` | retained | retained |  |
| NUMPY_ADD/D | `numpy.add` | retained | retained |  |
| NUMPY_ARGSORT/M | `numpy.argsort` | retained | retained |  |
| NUMPY_AVERAGE/M | `numpy.average` | retained | retained |  |
| NUMPY_AVERAGE/D | `numpy.average` | retained | retained |  |
| NUMPY_CONVOLVE/D | `numpy.convolve` | retained | retained |  |
| NUMPY_CORRELATE/D | `numpy.correlate` | retained | retained |  |
| NUMPY_CUMPROD/M | `numpy.cumprod` | retained | retained |  |
| NUMPY_CUMSUM/M | `numpy.cumsum` | retained | retained |  |
| NUMPY_DIFF/M | `numpy.diff` | retained | retained |  |
| NUMPY_DIVIDE/D | `numpy.divide` | retained | retained |  |
| NUMPY_FLIP/M | `numpy.flip` | retained | retained |  |
| NUMPY_FLIPLR/M | `numpy.fliplr` | retained | retained |  |
| NUMPY_FLIPUD/M | `numpy.flipud` | retained | retained |  |
| NUMPY_GRADIENT/M | `numpy.gradient` | retained | retained |  |
| NUMPY_MAX/M | `numpy.max` | retained | retained |  |
| NUMPY_MEAN/M | `numpy.mean` | retained | retained |  |
| NUMPY_MIN/M | `numpy.min` | retained | retained |  |
| NUMPY_MULTIPLY/D | `numpy.multiply` | retained | retained |  |
| NUMPY_PROD/M | `numpy.prod` | retained | retained |  |
| NUMPY_SEARCHSORTED/D | `numpy.searchsorted` | retained | retained |  |
| NUMPY_SORT/M | `numpy.sort` | retained | retained |  |
| NUMPY_STD/M | `numpy.std` | retained | retained |  |
| NUMPY_SUBTRACT/D | `numpy.subtract` | retained | retained |  |
| NUMPY_SUM/M | `numpy.sum` | retained | retained |  |
| NUMPY_TAKE/D | `numpy.take` | retained | retained |  |
| NUMPY_TAKE_ALONG_AXIS/D | `numpy.take_along_axis` | retained | retained |  |
| NUMPY_TRANSPOSE/M | `numpy.transpose` | retained | retained |  |
| NUMPY_TRAPEZOID/M | `numpy.trapezoid` | retained | retained |  |
| NUMPY_VAR/M | `numpy.var` | retained | retained |  |
| OR/D | `+.`, `or` | retained | retained |  |
| PLUS/M | `+`, `plus` | retained | retained |  |
| PLUS/D | `+`, `plus` | retained | retained |  |
| POWER/M | `^`, `pow`, `power` | retained | retained |  |
| POWER/D | `^`, `pow`, `power` | retained | retained |  |
| RAVEL_APPEND/M | `,`, `append`, `ravel` | retained | retained |  |
| RAVEL_APPEND/D | `,`, `append`, `ravel` | retained | retained |  |
| REVERSE_ROTATE/M | `reverse`, `rotate`, `&#124;.` | retained | retained |  |
| REVERSE_ROTATE/D | `reverse`, `rotate`, `&#124;.` | retained | retained |  |
| RIGHT/M | `]`, `identity`, `right` | free-wiring | free-wiring |  |
| RIGHT/D | `]`, `identity`, `right` | free-wiring | free-wiring |  |
| SCIPY_INTEGRATE_CUMULATIVE_TRAPEZOID/M | `scipy.integrate.cumulative_trapezoid` | retained | retained |  |
| SCIPY_INTEGRATE_SIMPSON/M | `scipy.integrate.simpson` | retained | retained |  |
| SCIPY_INTEGRATE_TRAPEZOID/M | `scipy.integrate.trapezoid` | retained | retained |  |
| SCIPY_SPECIAL_LOGSUMEXP/M | `scipy.special.logsumexp` | retained | retained |  |
| SCIPY_SPECIAL_LOG_SOFTMAX/M | `scipy.special.log_softmax` | retained | retained |  |
| SCIPY_SPECIAL_SOFTMAX/M | `scipy.special.softmax` | retained | retained |  |
| SHAPE_RESHAPE/M | `$`, `reshape`, `shape` | retained | retained |  |
| SHAPE_RESHAPE/D | `$`, `reshape`, `shape` | retained | retained |  |
| SOLVE/D | `solve` | retained | retained |  |
| SQRT/M | `%:`, `root`, `sqrt` | retained | retained |  |
| SQRT/D | `%:`, `root`, `sqrt` | retained | retained |  |
| SQUARE/M | `*:`, `nand`, `square` | retained | bounded-substitution | square-reflex |
| SQUARE/D | `*:`, `nand`, `square` | retained | uncovered |  |
| STITCH/M | `,.`, `stitch` | retained | retained |  |
| STITCH/D | `,.`, `stitch` | retained | retained |  |
| TAIL/M | `tail`, `{:` | retained | retained |  |
| TALLY/M | `#`, `copy`, `filter`, `tally` | retained | bounded-substitution | leading-count |
| TALLY/D | `#`, `copy`, `filter`, `tally` | retained | bounded-substitution | count-vector-copy |
| TIMES/M | `*`, `times` | retained | retained |  |
| TIMES/D | `*`, `times` | retained | retained |  |
| TRANSPOSE/M | `transpose`, `&#124;:` | retained | bounded-substitution | transpose-gather, transpose-take |
| TRANSPOSE/D | `transpose`, `&#124;:` | retained | uncovered |  |
| UNEQUAL/D | `ne`, `unequal`, `~:` | retained | retained |  |
| numpy_absolute/M | `numpy.absolute` | retained | retained |  |
| numpy_acosh/M | `numpy.acosh` | retained | retained |  |
| numpy_all/M | `numpy.all` | retained | retained |  |
| numpy_angle/M | `numpy.angle` | retained | retained |  |
| numpy_any/M | `numpy.any` | retained | retained |  |
| numpy_arccos/M | `numpy.arccos` | retained | retained |  |
| numpy_arcsin/M | `numpy.arcsin` | retained | retained |  |
| numpy_arctan/M | `numpy.arctan` | retained | retained |  |
| numpy_arctan2/D | `numpy.arctan2` | retained | retained |  |
| numpy_argmax/M | `numpy.argmax` | retained | retained |  |
| numpy_argmin/M | `numpy.argmin` | retained | retained |  |
| numpy_asinh/M | `numpy.asinh` | retained | retained |  |
| numpy_atanh/M | `numpy.atanh` | retained | retained |  |
| numpy_cbrt/M | `numpy.cbrt` | retained | retained |  |
| numpy_ceil/M | `numpy.ceil` | retained | retained |  |
| numpy_conjugate/M | `numpy.conjugate` | retained | retained |  |
| numpy_copysign/D | `numpy.copysign` | retained | retained |  |
| numpy_cos/M | `numpy.cos` | retained | retained |  |
| numpy_cosh/M | `numpy.cosh` | retained | retained |  |
| numpy_count_nonzero/M | `numpy.count_nonzero` | retained | retained |  |
| numpy_deg2rad/M | `numpy.deg2rad` | retained | retained |  |
| numpy_exp/M | `numpy.exp` | retained | retained |  |
| numpy_exp2/M | `numpy.exp2` | retained | retained |  |
| numpy_expm1/M | `numpy.expm1` | retained | retained |  |
| numpy_floor/M | `numpy.floor` | retained | retained |  |
| numpy_fmod/D | `numpy.fmod` | retained | retained |  |
| numpy_heaviside/D | `numpy.heaviside` | retained | retained |  |
| numpy_hypot/D | `numpy.hypot` | retained | retained |  |
| numpy_i0/M | `numpy.i0` | retained | retained |  |
| numpy_imag/M | `numpy.imag` | retained | retained |  |
| numpy_isfinite/M | `numpy.isfinite` | retained | retained |  |
| numpy_isinf/M | `numpy.isinf` | retained | retained |  |
| numpy_isnan/M | `numpy.isnan` | retained | retained |  |
| numpy_isneginf/M | `numpy.isneginf` | retained | retained |  |
| numpy_isposinf/M | `numpy.isposinf` | retained | retained |  |
| numpy_log/M | `numpy.log` | retained | retained |  |
| numpy_log10/M | `numpy.log10` | retained | retained |  |
| numpy_log1p/M | `numpy.log1p` | retained | retained |  |
| numpy_log2/M | `numpy.log2` | retained | retained |  |
| numpy_logaddexp/D | `numpy.logaddexp` | retained | retained |  |
| numpy_logical_not/M | `numpy.logical_not` | retained | retained |  |
| numpy_maximum/D | `numpy.maximum` | retained | retained |  |
| numpy_minimum/D | `numpy.minimum` | retained | retained |  |
| numpy_nan_to_num/M | `numpy.nan_to_num` | retained | retained |  |
| numpy_nanmax/M | `numpy.nanmax` | retained | retained |  |
| numpy_nanmean/M | `numpy.nanmean` | retained | retained |  |
| numpy_nanmin/M | `numpy.nanmin` | retained | retained |  |
| numpy_nanprod/M | `numpy.nanprod` | retained | retained |  |
| numpy_nansum/M | `numpy.nansum` | retained | retained |  |
| numpy_negative/M | `numpy.negative` | retained | retained |  |
| numpy_nextafter/D | `numpy.nextafter` | retained | retained |  |
| numpy_positive/M | `numpy.positive` | retained | retained |  |
| numpy_power/D | `numpy.power` | retained | retained |  |
| numpy_ptp/M | `numpy.ptp` | retained | retained |  |
| numpy_rad2deg/M | `numpy.rad2deg` | retained | retained |  |
| numpy_real/M | `numpy.real` | retained | retained |  |
| numpy_reciprocal/M | `numpy.reciprocal` | retained | retained |  |
| numpy_rint/M | `numpy.rint` | retained | retained |  |
| numpy_sign/M | `numpy.sign` | retained | retained |  |
| numpy_signbit/M | `numpy.signbit` | retained | retained |  |
| numpy_sin/M | `numpy.sin` | retained | retained |  |
| numpy_sinc/M | `numpy.sinc` | retained | retained |  |
| numpy_sinh/M | `numpy.sinh` | retained | retained |  |
| numpy_spacing/M | `numpy.spacing` | retained | retained |  |
| numpy_sqrt/M | `numpy.sqrt` | retained | retained |  |
| numpy_square/M | `numpy.square` | retained | retained |  |
| numpy_tan/M | `numpy.tan` | retained | retained |  |
| numpy_tanh/M | `numpy.tanh` | retained | retained |  |
| numpy_trunc/M | `numpy.trunc` | retained | retained |  |
| scipy_special_cbrt/M | `scipy.special.cbrt` | retained | retained |  |
| scipy_special_entr/M | `scipy.special.entr` | retained | retained |  |
| scipy_special_erf/M | `scipy.special.erf` | retained | retained |  |
| scipy_special_erfc/M | `scipy.special.erfc` | retained | retained |  |
| scipy_special_expit/M | `scipy.special.expit` | retained | retained |  |
| scipy_special_exprel/M | `scipy.special.exprel` | retained | retained |  |
| scipy_special_i0/M | `scipy.special.i0` | retained | retained |  |
| scipy_special_i0e/M | `scipy.special.i0e` | retained | retained |  |
| scipy_special_i1/M | `scipy.special.i1` | retained | retained |  |
| scipy_special_i1e/M | `scipy.special.i1e` | retained | retained |  |
| scipy_special_log1p/M | `scipy.special.log1p` | retained | retained |  |
| scipy_special_log_expit/M | `scipy.special.log_expit` | retained | retained |  |
| scipy_special_logit/M | `scipy.special.logit` | retained | retained |  |
| scipy_special_ndtr/M | `scipy.special.ndtr` | retained | retained |  |
| scipy_special_rel_entr/D | `scipy.special.rel_entr` | retained | retained |  |
| scipy_special_softplus/M | `scipy.special.softplus` | retained | retained |  |
| scipy_special_xlog1py/D | `scipy.special.xlog1py` | retained | retained |  |
| scipy_special_xlogy/D | `scipy.special.xlogy` | retained | retained |  |
| modifier/ATOP/M | `@`, `atop` | retained | retained |  |
| modifier/ATOP/D | `@`, `atop` | retained | retained |  |
| modifier/AXIS/M | `axis` | retained | retained |  |
| modifier/AXIS/D | `axis` | retained | retained |  |
| modifier/BIND/M | `&`, `bind` | free-wiring | free-wiring |  |
| modifier/BIND/D | `&`, `bind` | free-wiring | free-wiring |  |
| modifier/COMPOSE/M | `@:`, `of` | free-wiring | free-wiring |  |
| modifier/COMPOSE/D | `@:`, `of` | free-wiring | free-wiring |  |
| modifier/DERIVATIVE/M | `derivative` | retained | retained |  |
| modifier/DOT/D | `.` | retained | retained |  |
| modifier/FLOOD/D | `flood` | retained | retained |  |
| modifier/INSERT/M | `/`, `insert`, `table` | retained | retained |  |
| modifier/INSERT/D | `/`, `insert`, `table` | retained | retained |  |
| modifier/PREFIX/M | `\`, `infix`, `prefix`, `scan` | retained | retained |  |
| modifier/PREFIX/D | `\`, `infix`, `prefix`, `scan` | retained | retained |  |
| modifier/RANK/M | `"`, `rank` | retained | retained |  |
| modifier/RANK/D | `"`, `rank` | retained | retained |  |
| modifier/REFLEX/M | `reflex`, `~` | free-wiring | free-wiring |  |
| modifier/REFLEX/D | `reflex`, `~` | free-wiring | free-wiring |  |
| modifier/REPEAT/M | `^:`, `repeat` | retained | retained |  |
| modifier/REPEAT/D | `^:`, `repeat` | retained | retained |  |
| modifier/SUFFIX/M | `\.`, `outfix`, `suffix` | retained | retained |  |
| modifier/SUFFIX/D | `\.`, `outfix`, `suffix` | retained | retained |  |
| cos/M | `cos` | syntax-expanded | syntax-expanded |  |
| dot/D | `dot` | syntax-expanded | syntax-expanded |  |
| mean/M | `mean` | syntax-expanded | uncovered |  |
| mean/D | `mean` | syntax-expanded | uncovered |  |
| sin/M | `sin` | syntax-expanded | syntax-expanded |  |
| sum/M | `sum` | syntax-expanded | syntax-expanded |  |
| sum/D | `sum` | syntax-expanded | syntax-expanded |  |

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
