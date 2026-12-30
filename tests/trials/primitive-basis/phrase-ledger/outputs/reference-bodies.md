# Dependencies of executable reference bodies

66 named reference bodies use 47 distinct terminal leaves after expansion.

Each row shows how `Expr[..., optimize=False]` evaluates one name. The [body table](../../../../../src/mojj/_recipes.mojo) combines selected recipe phrases with arithmetic, logical and structural definitions. The Mojo parser expands built-in sugar. The [leaf rules](../README.md#leaf-rules-and-expansion) count each distinct valence and literal once and omit free wiring. For example, `nor` is the dyad `DOUBLE/D`. A projection like `right` needs no leaves.

The body column gives the written phrase. Where two alternatives appear, Float64 inputs use the default phrase and other accepted input types use the integral phrase. The ledger includes leaves from both alternatives, even if a particular call uses only one. Body leaves can include earlier names in this table. Terminal leaves are what remains after recursively expanding those names. For example, `numpy.any` uses `numpy.all`, which stays a terminal even though the compiler also recognizes the reverse construction. A forwarded axis reaches each reduction in the body.

For paired bits, the named word checks shape agreement first, then converts each participating pair to two bits. Empty results need no bit conversions. The four Boolean phrases reduce to less-than and one only after this conversion.

Each name still supplies its public ranks, domain checks, description and diagnostics. Optimized calls can use native code. The [inline substitution counts](ledger.md) and [trial witnesses](witnesses.md) answer separate questions. These dependencies alone establish neither irreducibility nor complete elimination of a primitive.

| Named target | Written body | Optional axis forwarded | Paired bits | Body leaves | Terminal leaves |
| --- | --- | --- | --- | --- | --- |
| `increment/M` | `plus bind 1` | no | no | `PLUS/D`, `literal/Bool/scalar/1` | `PLUS/D`, `literal/Bool/scalar/1` |
| `decrement/M` | `minus bind 1` | no | no | `MINUS/D`, `literal/Bool/scalar/1` | `MINUS/D`, `literal/Bool/scalar/1` |
| `double/M` | `plus reflex` | no | no | `PLUS/D` | `PLUS/D` |
| `square/M` | `times reflex` | no | no | `TIMES/D` | `TIMES/D` |
| `halve/M` | `times bind 0.5` | no | no | `TIMES/D`, `literal/Float64/scalar/0x3fe0000000000000` | `TIMES/D`, `literal/Float64/scalar/0x3fe0000000000000` |
| `and/D` | `((less bind 1) of left) less right` | no | yes | `LESS/D`, `literal/Bool/scalar/1` | `LESS/D`, `literal/Bool/scalar/1` |
| `nand/D` | `(less bind 1) of and` | no | yes | `AND/D`, `LESS/D`, `literal/Bool/scalar/1` | `LESS/D`, `literal/Bool/scalar/1` |
| `or/D` | `nand bind (less bind 1)` | no | yes | `LESS/D`, `SQUARE/D`, `literal/Bool/scalar/1` | `LESS/D`, `literal/Bool/scalar/1` |
| `nor/D` | `(less bind 1) of or` | no | yes | `LESS/D`, `OR/D`, `literal/Bool/scalar/1` | `LESS/D`, `literal/Bool/scalar/1` |
| `greater/D` | `less reflex` | no | no | `LESS/D` | `LESS/D` |
| `equal/D` | `(less nor greater) and (and bind ((less bind _) or (__ bind less)))` | no | no | `AND/D`, `DOUBLE/D`, `GREATER/D`, `LESS/D`, `OR/D`, `literal/Float64/scalar/0x7ff0000000000000`, `literal/Float64/scalar/0xfff0000000000000` | `LESS/D`, `literal/Bool/scalar/1`, `literal/Float64/scalar/0x7ff0000000000000`, `literal/Float64/scalar/0xfff0000000000000` |
| `unequal/D` | `(less bind 1) of equal` | no | no | `EQUAL/D`, `LESS/D`, `literal/Bool/scalar/1` | `LESS/D`, `literal/Bool/scalar/1`, `literal/Float64/scalar/0x7ff0000000000000`, `literal/Float64/scalar/0xfff0000000000000` |
| `less_equal/D` | `less or equal` | no | no | `EQUAL/D`, `LESS/D`, `OR/D` | `LESS/D`, `literal/Bool/scalar/1`, `literal/Float64/scalar/0x7ff0000000000000`, `literal/Float64/scalar/0xfff0000000000000` |
| `greater_equal/D` | `less_equal reflex` | no | no | `LESS_EQUAL/D` | `LESS/D`, `literal/Bool/scalar/1`, `literal/Float64/scalar/0x7ff0000000000000`, `literal/Float64/scalar/0xfff0000000000000` |
| `numpy.isnan/M` | `unequal reflex` | no | no | `UNEQUAL/D` | `LESS/D`, `literal/Bool/scalar/1`, `literal/Float64/scalar/0x7ff0000000000000`, `literal/Float64/scalar/0xfff0000000000000` |
| `numpy.logical_not/M` | `equal bind 0` | no | no | `EQUAL/D`, `literal/Bool/scalar/0` | `LESS/D`, `literal/Bool/scalar/0`, `literal/Bool/scalar/1`, `literal/Float64/scalar/0x7ff0000000000000`, `literal/Float64/scalar/0xfff0000000000000` |
| `numpy.isposinf/M` | `equal bind _` | no | no | `EQUAL/D`, `literal/Float64/scalar/0x7ff0000000000000` | `LESS/D`, `literal/Bool/scalar/1`, `literal/Float64/scalar/0x7ff0000000000000`, `literal/Float64/scalar/0xfff0000000000000` |
| `numpy.isneginf/M` | `equal bind __` | no | no | `EQUAL/D`, `literal/Float64/scalar/0xfff0000000000000` | `LESS/D`, `literal/Bool/scalar/1`, `literal/Float64/scalar/0x7ff0000000000000`, `literal/Float64/scalar/0xfff0000000000000` |
| `numpy.isinf/M` | `numpy.isposinf or numpy.isneginf` | no | no | `OR/D`, `numpy_isneginf/M`, `numpy_isposinf/M` | `LESS/D`, `literal/Bool/scalar/1`, `literal/Float64/scalar/0x7ff0000000000000`, `literal/Float64/scalar/0xfff0000000000000` |
| `divide/M` | `1 bind divide` | no | no | `DIVIDE/D`, `literal/Bool/scalar/1` | `DIVIDE/D`, `literal/Bool/scalar/1` |
| `negate/M` | `right numpy.copysign ((0 bind minus) of (1.0 bind numpy.copysign))` for Float64<br>`0 bind minus` for other accepted inputs | no | no | `MINUS/D`, `literal/Bool/scalar/0`, `literal/Float64/scalar/0x3ff0000000000000`, `numpy_copysign/D` | `MINUS/D`, `literal/Bool/scalar/0`, `literal/Float64/scalar/0x3ff0000000000000`, `numpy_copysign/D` |
| `numpy.reciprocal/M` | `divide` | no | no | `DIVIDE/M` | `DIVIDE/D`, `literal/Bool/scalar/1` |
| `numpy.negative/M` | `negate` for Float64<br>`numpy.multiply bind _1` for other accepted inputs | no | no | `MINUS/M`, `NUMPY_MULTIPLY/D`, `literal/Int64/scalar/-1` | `MINUS/D`, `NUMPY_MULTIPLY/D`, `literal/Bool/scalar/0`, `literal/Float64/scalar/0x3ff0000000000000`, `literal/Int64/scalar/-1`, `numpy_copysign/D` |
| `numpy.absolute/M` | `numpy.copysign bind 1.0` for Float64<br>`(abs of (right numpy.add (less bind 0))) numpy.add (less bind 0)` for other accepted inputs | no | no | `LESS/D`, `MAGNITUDE_RESIDUE/M`, `NUMPY_ADD/D`, `literal/Bool/scalar/0`, `literal/Float64/scalar/0x3ff0000000000000`, `numpy_copysign/D` | `LESS/D`, `MAGNITUDE_RESIDUE/M`, `NUMPY_ADD/D`, `literal/Bool/scalar/0`, `literal/Float64/scalar/0x3ff0000000000000`, `numpy_copysign/D` |
| `numpy.ceil/M` | `negate of numpy.floor of negate` for Float64<br>`right` for other accepted inputs | no | no | `MINUS/M`, `numpy_floor/M` | `MINUS/D`, `literal/Bool/scalar/0`, `literal/Float64/scalar/0x3ff0000000000000`, `numpy_copysign/D`, `numpy_floor/M` |
| `numpy.trunc/M` | `(numpy.floor of numpy.absolute) numpy.copysign right` for Float64<br>`right` for other accepted inputs | no | no | `numpy_absolute/M`, `numpy_copysign/D`, `numpy_floor/M` | `LESS/D`, `MAGNITUDE_RESIDUE/M`, `NUMPY_ADD/D`, `literal/Bool/scalar/0`, `literal/Float64/scalar/0x3ff0000000000000`, `numpy_copysign/D`, `numpy_floor/M` |
| `numpy.signbit/M` | `(less bind 0.0) of (1.0 bind numpy.copysign)` for Float64<br>`less bind 0` for other accepted inputs | no | no | `LESS/D`, `literal/Bool/scalar/0`, `literal/Float64/scalar/0x0000000000000000`, `literal/Float64/scalar/0x3ff0000000000000`, `numpy_copysign/D` | `LESS/D`, `literal/Bool/scalar/0`, `literal/Float64/scalar/0x0000000000000000`, `literal/Float64/scalar/0x3ff0000000000000`, `numpy_copysign/D` |
| `numpy.isfinite/M` | `numpy.isinf nor numpy.isnan` | no | no | `DOUBLE/D`, `numpy_isinf/M`, `numpy_isnan/M` | `LESS/D`, `literal/Bool/scalar/1`, `literal/Float64/scalar/0x7ff0000000000000`, `literal/Float64/scalar/0xfff0000000000000` |
| `scipy.special.expit/M` | `numpy.reciprocal of increment of numpy.exp of numpy.negative` | no | no | `GREATER_EQUAL/M`, `numpy_exp/M`, `numpy_negative/M`, `numpy_reciprocal/M` | `DIVIDE/D`, `MINUS/D`, `NUMPY_MULTIPLY/D`, `PLUS/D`, `literal/Bool/scalar/0`, `literal/Bool/scalar/1`, `literal/Float64/scalar/0x3ff0000000000000`, `literal/Int64/scalar/-1`, `numpy_copysign/D`, `numpy_exp/M` |
| `numpy.std/M` | `numpy.sqrt of numpy.var` | yes | no | `NUMPY_VAR/M`, `numpy_sqrt/M` | `NUMPY_VAR/M`, `numpy_sqrt/M` |
| `numpy.any/M` | `numpy.logical_not of numpy.all of numpy.logical_not` | yes | no | `numpy_all/M`, `numpy_logical_not/M` | `LESS/D`, `literal/Bool/scalar/0`, `literal/Bool/scalar/1`, `literal/Float64/scalar/0x7ff0000000000000`, `literal/Float64/scalar/0xfff0000000000000`, `numpy_all/M` |
| `numpy.max/M` | `numpy.negative of numpy.min of numpy.negative` | yes | no | `NUMPY_MIN/M`, `numpy_negative/M` | `MINUS/D`, `NUMPY_MIN/M`, `NUMPY_MULTIPLY/D`, `literal/Bool/scalar/0`, `literal/Float64/scalar/0x3ff0000000000000`, `literal/Int64/scalar/-1`, `numpy_copysign/D` |
| `numpy.maximum/D` | `numpy.negative of ((numpy.negative of left) numpy.minimum (numpy.negative of right))` | no | no | `numpy_minimum/D`, `numpy_negative/M` | `MINUS/D`, `NUMPY_MULTIPLY/D`, `literal/Bool/scalar/0`, `literal/Float64/scalar/0x3ff0000000000000`, `literal/Int64/scalar/-1`, `numpy_copysign/D`, `numpy_minimum/D` |
| `numpy.deg2rad/M` | `times bind 0.017453292519943295` | no | no | `TIMES/D`, `literal/Float64/scalar/0x3f91df46a2529d39` | `TIMES/D`, `literal/Float64/scalar/0x3f91df46a2529d39` |
| `numpy.rad2deg/M` | `times bind 57.29577951308232` | no | no | `TIMES/D`, `literal/Float64/scalar/0x404ca5dc1a63c1f8` | `TIMES/D`, `literal/Float64/scalar/0x404ca5dc1a63c1f8` |
| `numpy.nanmax/M` | `numpy.negative of numpy.nanmin of numpy.negative` | yes | no | `numpy_nanmin/M`, `numpy_negative/M` | `MINUS/D`, `NUMPY_MULTIPLY/D`, `literal/Bool/scalar/0`, `literal/Float64/scalar/0x3ff0000000000000`, `literal/Int64/scalar/-1`, `numpy_copysign/D`, `numpy_nanmin/M` |
| `numpy.ptp/M` | `numpy.max minus numpy.min` | yes | no | `MINUS/D`, `NUMPY_MAX/M`, `NUMPY_MIN/M` | `MINUS/D`, `NUMPY_MIN/M`, `NUMPY_MULTIPLY/D`, `literal/Bool/scalar/0`, `literal/Float64/scalar/0x3ff0000000000000`, `literal/Int64/scalar/-1`, `numpy_copysign/D` |
| `scipy.special.softplus/M` | `numpy.negative of scipy.special.log_expit of numpy.negative` | no | no | `numpy_negative/M`, `scipy_special_log_expit/M` | `MINUS/D`, `NUMPY_MULTIPLY/D`, `literal/Bool/scalar/0`, `literal/Float64/scalar/0x3ff0000000000000`, `literal/Int64/scalar/-1`, `numpy_copysign/D`, `scipy_special_log_expit/M` |
| `numpy.square/M` | `numpy.multiply reflex` | no | no | `NUMPY_MULTIPLY/D` | `NUMPY_MULTIPLY/D` |
| `behead/M` | `1 bind drop` | no | no | `DROP/D`, `literal/Bool/scalar/1` | `DROP/D`, `literal/Bool/scalar/1` |
| `curtail/M` | `_1 bind drop` | no | no | `DROP/D`, `literal/Int64/scalar/-1` | `DROP/D`, `literal/Int64/scalar/-1` |
| `head/M` | `(0 bind gather) of (1 bind take)` | no | no | `GATHER/D`, `HEAD/D`, `literal/Bool/scalar/0`, `literal/Bool/scalar/1` | `GATHER/D`, `HEAD/D`, `literal/Bool/scalar/0`, `literal/Bool/scalar/1` |
| `tail/M` | `(0 bind gather) of (_1 bind take)` | no | no | `GATHER/D`, `HEAD/D`, `literal/Bool/scalar/0`, `literal/Int64/scalar/-1` | `GATHER/D`, `HEAD/D`, `literal/Bool/scalar/0`, `literal/Int64/scalar/-1` |
| `sign/M` | `((unequal bind 0) minus (double of (less bind 0))) plus (head of (0 bind take) of ravel)` | no | no | `DOUBLE/M`, `HEAD/D`, `HEAD/M`, `LESS/D`, `MINUS/D`, `PLUS/D`, `RAVEL_APPEND/M`, `UNEQUAL/D`, `literal/Bool/scalar/0` | `GATHER/D`, `HEAD/D`, `LESS/D`, `MINUS/D`, `PLUS/D`, `RAVEL_APPEND/M`, `literal/Bool/scalar/0`, `literal/Bool/scalar/1`, `literal/Float64/scalar/0x7ff0000000000000`, `literal/Float64/scalar/0xfff0000000000000` |
| `times/M` | `1 bind times` | no | no | `TIMES/D`, `literal/Bool/scalar/1` | `TIMES/D`, `literal/Bool/scalar/1` |
| `tally/M` | `head of (append bind 1) of shape` | no | no | `HEAD/M`, `RAVEL_APPEND/D`, `SHAPE_RESHAPE/M`, `literal/Bool/scalar/1` | `GATHER/D`, `HEAD/D`, `RAVEL_APPEND/D`, `SHAPE_RESHAPE/M`, `literal/Bool/scalar/0`, `literal/Bool/scalar/1` |
| `laminate/M` | `((1 bind append) of shape) reshape ravel` | no | no | `RAVEL_APPEND/D`, `RAVEL_APPEND/M`, `SHAPE_RESHAPE/D`, `SHAPE_RESHAPE/M`, `literal/Bool/scalar/1` | `RAVEL_APPEND/D`, `RAVEL_APPEND/M`, `SHAPE_RESHAPE/D`, `SHAPE_RESHAPE/M`, `literal/Bool/scalar/1` |
| `stitch/M` | `(tally append ((times insert) of behead of shape)) reshape ravel` | no | no | `DROP/M`, `RAVEL_APPEND/D`, `RAVEL_APPEND/M`, `SHAPE_RESHAPE/D`, `SHAPE_RESHAPE/M`, `TALLY/M`, `TIMES/D`, `modifier/INSERT/M` | `DROP/D`, `GATHER/D`, `HEAD/D`, `RAVEL_APPEND/D`, `RAVEL_APPEND/M`, `SHAPE_RESHAPE/D`, `SHAPE_RESHAPE/M`, `TIMES/D`, `literal/Bool/scalar/0`, `literal/Bool/scalar/1`, `modifier/INSERT/M` |
| `reverse/M` | `shape reshape ((ravel of iota of ((negate of tally) append (behead of shape))) gather ravel)` | no | no | `DROP/M`, `GATHER/D`, `IOTA/M`, `MINUS/M`, `RAVEL_APPEND/D`, `RAVEL_APPEND/M`, `SHAPE_RESHAPE/D`, `SHAPE_RESHAPE/M`, `TALLY/M` | `DROP/D`, `GATHER/D`, `HEAD/D`, `IOTA/M`, `MINUS/D`, `RAVEL_APPEND/D`, `RAVEL_APPEND/M`, `SHAPE_RESHAPE/D`, `SHAPE_RESHAPE/M`, `literal/Bool/scalar/0`, `literal/Bool/scalar/1`, `literal/Float64/scalar/0x3ff0000000000000`, `numpy_copysign/D` |
| `numpy.flip/M` | `shape reshape (reverse of ravel)` | no | no | `RAVEL_APPEND/M`, `REVERSE_ROTATE/M`, `SHAPE_RESHAPE/D`, `SHAPE_RESHAPE/M` | `DROP/D`, `GATHER/D`, `HEAD/D`, `IOTA/M`, `MINUS/D`, `RAVEL_APPEND/D`, `RAVEL_APPEND/M`, `SHAPE_RESHAPE/D`, `SHAPE_RESHAPE/M`, `literal/Bool/scalar/0`, `literal/Bool/scalar/1`, `literal/Float64/scalar/0x3ff0000000000000`, `numpy_copysign/D` |
| `stitch/D` | `append rank _1` | no | no | `RAVEL_APPEND/D`, `literal/Int64/scalar/-1`, `modifier/RANK/D` | `RAVEL_APPEND/D`, `literal/Int64/scalar/-1`, `modifier/RANK/D` |
| `laminate/D` | `append bind ((((copy bind 1) of sign of tally of shape) append shape) reshape ravel)` | no | no | `RAVEL_APPEND/D`, `RAVEL_APPEND/M`, `SHAPE_RESHAPE/D`, `SHAPE_RESHAPE/M`, `SIGN/M`, `TALLY/D`, `TALLY/M`, `literal/Bool/scalar/1` | `GATHER/D`, `HEAD/D`, `LESS/D`, `MINUS/D`, `PLUS/D`, `RAVEL_APPEND/D`, `RAVEL_APPEND/M`, `SHAPE_RESHAPE/D`, `SHAPE_RESHAPE/M`, `TALLY/D`, `literal/Bool/scalar/0`, `literal/Bool/scalar/1`, `literal/Float64/scalar/0x7ff0000000000000`, `literal/Float64/scalar/0xfff0000000000000` |
| `numpy.transpose/M` | `transpose` | no | no | `TRANSPOSE/M` | `TRANSPOSE/M` |
| `numpy.flipud/M` | `reverse` | no | no | `REVERSE_ROTATE/M` | `DROP/D`, `GATHER/D`, `HEAD/D`, `IOTA/M`, `MINUS/D`, `RAVEL_APPEND/D`, `RAVEL_APPEND/M`, `SHAPE_RESHAPE/D`, `SHAPE_RESHAPE/M`, `literal/Bool/scalar/0`, `literal/Bool/scalar/1`, `literal/Float64/scalar/0x3ff0000000000000`, `numpy_copysign/D` |
| `numpy.fliplr/M` | `reverse rank _1` | no | no | `REVERSE_ROTATE/M`, `literal/Int64/scalar/-1`, `modifier/RANK/M` | `DROP/D`, `GATHER/D`, `HEAD/D`, `IOTA/M`, `MINUS/D`, `RAVEL_APPEND/D`, `RAVEL_APPEND/M`, `SHAPE_RESHAPE/D`, `SHAPE_RESHAPE/M`, `literal/Bool/scalar/0`, `literal/Bool/scalar/1`, `literal/Float64/scalar/0x3ff0000000000000`, `literal/Int64/scalar/-1`, `modifier/RANK/M`, `numpy_copysign/D` |
| `numpy.sign/M` | `((numpy.isnan or numpy.logical_not) gather (((gather bind 1 _1) of numpy.signbit) append right)) rank 0` | no | no | `GATHER/D`, `OR/D`, `RAVEL_APPEND/D`, `literal/Bool/scalar/0`, `literal/Int64/vector[2]/1,-1`, `modifier/RANK/M`, `numpy_isnan/M`, `numpy_logical_not/M`, `numpy_signbit/M` | `GATHER/D`, `LESS/D`, `RAVEL_APPEND/D`, `literal/Bool/scalar/0`, `literal/Bool/scalar/1`, `literal/Float64/scalar/0x0000000000000000`, `literal/Float64/scalar/0x3ff0000000000000`, `literal/Float64/scalar/0x7ff0000000000000`, `literal/Float64/scalar/0xfff0000000000000`, `literal/Int64/vector[2]/1,-1`, `modifier/RANK/M`, `numpy_copysign/D` |
| `numpy.angle/M` | `(numpy.isnan gather (((gather bind 0.0 3.141592653589793) of numpy.signbit) append right)) rank 0` | no | no | `GATHER/D`, `RAVEL_APPEND/D`, `literal/Bool/scalar/0`, `literal/Float64/vector[2]/0x0000000000000000,0x400921fb54442d18`, `modifier/RANK/M`, `numpy_isnan/M`, `numpy_signbit/M` | `GATHER/D`, `LESS/D`, `RAVEL_APPEND/D`, `literal/Bool/scalar/0`, `literal/Bool/scalar/1`, `literal/Float64/scalar/0x0000000000000000`, `literal/Float64/scalar/0x3ff0000000000000`, `literal/Float64/scalar/0x7ff0000000000000`, `literal/Float64/scalar/0xfff0000000000000`, `literal/Float64/vector[2]/0x0000000000000000,0x400921fb54442d18`, `modifier/RANK/M`, `numpy_copysign/D` |
| `numpy.imag/M` | `shape reshape (head of (0 bind take) of ravel)` | no | no | `HEAD/D`, `HEAD/M`, `RAVEL_APPEND/M`, `SHAPE_RESHAPE/D`, `SHAPE_RESHAPE/M`, `literal/Bool/scalar/0` | `GATHER/D`, `HEAD/D`, `RAVEL_APPEND/M`, `SHAPE_RESHAPE/D`, `SHAPE_RESHAPE/M`, `literal/Bool/scalar/0`, `literal/Bool/scalar/1` |
| `plus/M` | `right` | no | no | none | none |
| `numpy.real/M` | `right` | no | no | none | none |
| `numpy.positive/M` | `right` | no | no | none | none |
| `numpy.conjugate/M` | `right` | no | no | none | none |
| `scipy.special.cbrt/M` | `numpy.cbrt` | no | no | `numpy_cbrt/M` | `numpy_cbrt/M` |
| `scipy.special.log1p/M` | `numpy.log1p` | no | no | `numpy_log1p/M` | `numpy_log1p/M` |
| `scipy.special.i0/M` | `numpy.i0` | no | no | `numpy_i0/M` | `numpy_i0/M` |
| `scipy.integrate.trapezoid/M` | `numpy.trapezoid` | yes | no | `NUMPY_TRAPEZOID/M` | `NUMPY_TRAPEZOID/M` |

## Terminal dependencies

| Terminal leaf | Reference targets requiring it |
| --- | --- |
| `DIVIDE/D` | `DIVIDE/M`, `numpy_reciprocal/M`, `scipy_special_expit/M` |
| `DROP/D` | `CURTAIL/M`, `DROP/M`, `NUMPY_FLIP/M`, `NUMPY_FLIPLR/M`, `NUMPY_FLIPUD/M`, `REVERSE_ROTATE/M`, `STITCH/M` |
| `GATHER/D` | `HEAD/M`, `LAMINATE/D`, `NUMPY_FLIP/M`, `NUMPY_FLIPLR/M`, `NUMPY_FLIPUD/M`, `REVERSE_ROTATE/M`, `SIGN/M`, `STITCH/M`, `TAIL/M`, `TALLY/M`, `numpy_angle/M`, `numpy_imag/M`, `numpy_sign/M` |
| `HEAD/D` | `HEAD/M`, `LAMINATE/D`, `NUMPY_FLIP/M`, `NUMPY_FLIPLR/M`, `NUMPY_FLIPUD/M`, `REVERSE_ROTATE/M`, `SIGN/M`, `STITCH/M`, `TAIL/M`, `TALLY/M`, `numpy_imag/M` |
| `IOTA/M` | `NUMPY_FLIP/M`, `NUMPY_FLIPLR/M`, `NUMPY_FLIPUD/M`, `REVERSE_ROTATE/M` |
| `LESS/D` | `AND/D`, `DOUBLE/D`, `EQUAL/D`, `GREATER/D`, `GREATER_EQUAL/D`, `LAMINATE/D`, `LESS_EQUAL/D`, `OR/D`, `SIGN/M`, `SQUARE/D`, `UNEQUAL/D`, `numpy_absolute/M`, `numpy_angle/M`, `numpy_any/M`, `numpy_isfinite/M`, `numpy_isinf/M`, `numpy_isnan/M`, `numpy_isneginf/M`, `numpy_isposinf/M`, `numpy_logical_not/M`, `numpy_sign/M`, `numpy_signbit/M`, `numpy_trunc/M` |
| `MAGNITUDE_RESIDUE/M` | `numpy_absolute/M`, `numpy_trunc/M` |
| `MINUS/D` | `LAMINATE/D`, `LESS_EQUAL/M`, `MINUS/M`, `NUMPY_FLIP/M`, `NUMPY_FLIPLR/M`, `NUMPY_FLIPUD/M`, `NUMPY_MAX/M`, `REVERSE_ROTATE/M`, `SIGN/M`, `numpy_ceil/M`, `numpy_maximum/D`, `numpy_nanmax/M`, `numpy_negative/M`, `numpy_ptp/M`, `scipy_special_expit/M`, `scipy_special_softplus/M` |
| `NUMPY_ADD/D` | `numpy_absolute/M`, `numpy_trunc/M` |
| `NUMPY_MIN/M` | `NUMPY_MAX/M`, `numpy_ptp/M` |
| `NUMPY_MULTIPLY/D` | `NUMPY_MAX/M`, `numpy_maximum/D`, `numpy_nanmax/M`, `numpy_negative/M`, `numpy_ptp/M`, `numpy_square/M`, `scipy_special_expit/M`, `scipy_special_softplus/M` |
| `NUMPY_TRAPEZOID/M` | `SCIPY_INTEGRATE_TRAPEZOID/M` |
| `NUMPY_VAR/M` | `NUMPY_STD/M` |
| `PLUS/D` | `DOUBLE/M`, `GREATER_EQUAL/M`, `LAMINATE/D`, `SIGN/M`, `scipy_special_expit/M` |
| `RAVEL_APPEND/D` | `LAMINATE/D`, `LAMINATE/M`, `NUMPY_FLIP/M`, `NUMPY_FLIPLR/M`, `NUMPY_FLIPUD/M`, `REVERSE_ROTATE/M`, `STITCH/D`, `STITCH/M`, `TALLY/M`, `numpy_angle/M`, `numpy_sign/M` |
| `RAVEL_APPEND/M` | `LAMINATE/D`, `LAMINATE/M`, `NUMPY_FLIP/M`, `NUMPY_FLIPLR/M`, `NUMPY_FLIPUD/M`, `REVERSE_ROTATE/M`, `SIGN/M`, `STITCH/M`, `numpy_imag/M` |
| `SHAPE_RESHAPE/D` | `LAMINATE/D`, `LAMINATE/M`, `NUMPY_FLIP/M`, `NUMPY_FLIPLR/M`, `NUMPY_FLIPUD/M`, `REVERSE_ROTATE/M`, `STITCH/M`, `numpy_imag/M` |
| `SHAPE_RESHAPE/M` | `LAMINATE/D`, `LAMINATE/M`, `NUMPY_FLIP/M`, `NUMPY_FLIPLR/M`, `NUMPY_FLIPUD/M`, `REVERSE_ROTATE/M`, `STITCH/M`, `TALLY/M`, `numpy_imag/M` |
| `TALLY/D` | `LAMINATE/D` |
| `TIMES/D` | `MATCH_HALVE/M`, `SQUARE/M`, `STITCH/M`, `TIMES/M`, `numpy_deg2rad/M`, `numpy_rad2deg/M` |
| `TRANSPOSE/M` | `NUMPY_TRANSPOSE/M` |
| `literal/Bool/scalar/0` | `HEAD/M`, `LAMINATE/D`, `MINUS/M`, `NUMPY_FLIP/M`, `NUMPY_FLIPLR/M`, `NUMPY_FLIPUD/M`, `NUMPY_MAX/M`, `REVERSE_ROTATE/M`, `SIGN/M`, `STITCH/M`, `TAIL/M`, `TALLY/M`, `numpy_absolute/M`, `numpy_angle/M`, `numpy_any/M`, `numpy_ceil/M`, `numpy_imag/M`, `numpy_logical_not/M`, `numpy_maximum/D`, `numpy_nanmax/M`, `numpy_negative/M`, `numpy_ptp/M`, `numpy_sign/M`, `numpy_signbit/M`, `numpy_trunc/M`, `scipy_special_expit/M`, `scipy_special_softplus/M` |
| `literal/Bool/scalar/1` | `AND/D`, `DIVIDE/M`, `DOUBLE/D`, `DROP/M`, `EQUAL/D`, `GREATER_EQUAL/D`, `GREATER_EQUAL/M`, `HEAD/M`, `LAMINATE/D`, `LAMINATE/M`, `LESS_EQUAL/D`, `LESS_EQUAL/M`, `NUMPY_FLIP/M`, `NUMPY_FLIPLR/M`, `NUMPY_FLIPUD/M`, `OR/D`, `REVERSE_ROTATE/M`, `SIGN/M`, `SQUARE/D`, `STITCH/M`, `TALLY/M`, `TIMES/M`, `UNEQUAL/D`, `numpy_angle/M`, `numpy_any/M`, `numpy_imag/M`, `numpy_isfinite/M`, `numpy_isinf/M`, `numpy_isnan/M`, `numpy_isneginf/M`, `numpy_isposinf/M`, `numpy_logical_not/M`, `numpy_reciprocal/M`, `numpy_sign/M`, `scipy_special_expit/M` |
| `literal/Float64/scalar/0x0000000000000000` | `numpy_angle/M`, `numpy_sign/M`, `numpy_signbit/M` |
| `literal/Float64/scalar/0x3f91df46a2529d39` | `numpy_deg2rad/M` |
| `literal/Float64/scalar/0x3fe0000000000000` | `MATCH_HALVE/M` |
| `literal/Float64/scalar/0x3ff0000000000000` | `MINUS/M`, `NUMPY_FLIP/M`, `NUMPY_FLIPLR/M`, `NUMPY_FLIPUD/M`, `NUMPY_MAX/M`, `REVERSE_ROTATE/M`, `numpy_absolute/M`, `numpy_angle/M`, `numpy_ceil/M`, `numpy_maximum/D`, `numpy_nanmax/M`, `numpy_negative/M`, `numpy_ptp/M`, `numpy_sign/M`, `numpy_signbit/M`, `numpy_trunc/M`, `scipy_special_expit/M`, `scipy_special_softplus/M` |
| `literal/Float64/scalar/0x404ca5dc1a63c1f8` | `numpy_rad2deg/M` |
| `literal/Float64/scalar/0x7ff0000000000000` | `EQUAL/D`, `GREATER_EQUAL/D`, `LAMINATE/D`, `LESS_EQUAL/D`, `SIGN/M`, `UNEQUAL/D`, `numpy_angle/M`, `numpy_any/M`, `numpy_isfinite/M`, `numpy_isinf/M`, `numpy_isnan/M`, `numpy_isneginf/M`, `numpy_isposinf/M`, `numpy_logical_not/M`, `numpy_sign/M` |
| `literal/Float64/scalar/0xfff0000000000000` | `EQUAL/D`, `GREATER_EQUAL/D`, `LAMINATE/D`, `LESS_EQUAL/D`, `SIGN/M`, `UNEQUAL/D`, `numpy_angle/M`, `numpy_any/M`, `numpy_isfinite/M`, `numpy_isinf/M`, `numpy_isnan/M`, `numpy_isneginf/M`, `numpy_isposinf/M`, `numpy_logical_not/M`, `numpy_sign/M` |
| `literal/Float64/vector[2]/0x0000000000000000,0x400921fb54442d18` | `numpy_angle/M` |
| `literal/Int64/scalar/-1` | `CURTAIL/M`, `NUMPY_FLIPLR/M`, `NUMPY_MAX/M`, `STITCH/D`, `TAIL/M`, `numpy_maximum/D`, `numpy_nanmax/M`, `numpy_negative/M`, `numpy_ptp/M`, `scipy_special_expit/M`, `scipy_special_softplus/M` |
| `literal/Int64/vector[2]/1,-1` | `numpy_sign/M` |
| `modifier/INSERT/M` | `STITCH/M` |
| `modifier/RANK/D` | `STITCH/D` |
| `modifier/RANK/M` | `NUMPY_FLIPLR/M`, `numpy_angle/M`, `numpy_sign/M` |
| `numpy_all/M` | `numpy_any/M` |
| `numpy_cbrt/M` | `scipy_special_cbrt/M` |
| `numpy_copysign/D` | `MINUS/M`, `NUMPY_FLIP/M`, `NUMPY_FLIPLR/M`, `NUMPY_FLIPUD/M`, `NUMPY_MAX/M`, `REVERSE_ROTATE/M`, `numpy_absolute/M`, `numpy_angle/M`, `numpy_ceil/M`, `numpy_maximum/D`, `numpy_nanmax/M`, `numpy_negative/M`, `numpy_ptp/M`, `numpy_sign/M`, `numpy_signbit/M`, `numpy_trunc/M`, `scipy_special_expit/M`, `scipy_special_softplus/M` |
| `numpy_exp/M` | `scipy_special_expit/M` |
| `numpy_floor/M` | `numpy_ceil/M`, `numpy_trunc/M` |
| `numpy_i0/M` | `scipy_special_i0/M` |
| `numpy_log1p/M` | `scipy_special_log1p/M` |
| `numpy_minimum/D` | `numpy_maximum/D` |
| `numpy_nanmin/M` | `numpy_nanmax/M` |
| `numpy_sqrt/M` | `NUMPY_STD/M` |
| `scipy_special_log_expit/M` | `scipy_special_softplus/M` |
