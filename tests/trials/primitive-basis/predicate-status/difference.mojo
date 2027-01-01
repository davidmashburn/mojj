"""Compare last-axis difference bits, shapes, and fenv with native numpy.diff."""

from std.benchmark import keep
from std.ffi import external_call
from std.memory import bitcast
from std.testing import assert_equal, assert_true

import mojj as jj


comptime CHECKED = "(behead minus curtail) rank 1"
comptime WRAPPING = "(behead numpy.subtract curtail) rank 1"
comptime CLEAR_STATUS = Int32(0)
comptime PRESET_STATUS = Int32(1)  # flags.c raises INVALID | INEXACT.
comptime SIGN_BIT = UInt64(0x8000000000000000)
comptime ZERO_BITS = UInt64(0)
comptime LEAST_SUBNORMAL_BITS = UInt64(1)
comptime GREATEST_SUBNORMAL_BITS = UInt64(0x000fffffffffffff)
comptime LEAST_NORMAL_BITS = UInt64(0x0010000000000000)
comptime ONE_BITS = UInt64(0x3ff0000000000000)
comptime GREATEST_FINITE_BITS = UInt64(0x7fefffffffffffff)
comptime INFINITY_BITS = UInt64(0x7ff0000000000000)
comptime POSITIVE_QUIET_NAN_BITS = UInt64(0x7ff8000000000041)
comptime NEGATIVE_QUIET_NAN_BITS = UInt64(0xfff8000000000042)
comptime POSITIVE_SIGNALING_NAN_BITS = UInt64(0x7ff0000000000035)
comptime NEGATIVE_SIGNALING_NAN_BITS = UInt64(0xfff0000000000211)


@no_inline
def retain(y: jj.Noun):
    for x in y.float_values:
        keep(x)


@no_inline
def check[phrase: StringLiteral, optimize: Bool](y: jj.Noun, raised: Int32) raises:
    var native_before = external_call["prepare_flags", Int32](raised)
    var expected = jj.numpy_diff(y)
    retain(expected)
    var native_after = external_call["read_flags", Int32]()

    var phrase_before = external_call["prepare_flags", Int32](raised)
    var actual = jj.Expr[phrase, optimize=optimize].monad(y)
    retain(actual)
    var phrase_after = external_call["read_flags", Int32]()

    var context = String(phrase) + " optimize=" + String(optimize)
    context += " raised=" + String(raised) + " dims=" + String(y.dims())
    for x in y.float_values:
        context += " " + String(bitcast[DType.uint64](x))
    assert_equal(phrase_before, native_before, context)
    assert_equal(phrase_after, native_after, context)
    assert_true(actual.is_float64(), context)
    assert_equal(actual.rank, expected.rank, context)
    assert_equal(actual.dims(), expected.dims(), context)
    assert_equal(actual.length(), expected.length(), context)
    for i in range(expected.length()):
        assert_equal(bitcast[DType.uint64](actual.float_values[i]),
                     bitcast[DType.uint64](expected.float_values[i]), context)
    if expected.length() == 0:
        assert_equal(native_after, native_before, context)


def observe(y: jj.Noun) raises:
    for raised in [CLEAR_STATUS, PRESET_STATUS]:
        comptime for mode in range(2):
            comptime optimize = mode == 1
            check[CHECKED, optimize](y, raised)
            check[WRAPPING, optimize](y, raised)


def main() raises:
    var magnitudes: List[UInt64] = [
        ZERO_BITS, LEAST_SUBNORMAL_BITS, GREATEST_SUBNORMAL_BITS,
        LEAST_NORMAL_BITS, ONE_BITS, GREATEST_FINITE_BITS, INFINITY_BITS,
    ]
    var atoms = List[Float64]()
    for bits in magnitudes:
        atoms.append(bitcast[DType.float64](bits))
        atoms.append(bitcast[DType.float64](bits | SIGN_BIT))
    for bits in [POSITIVE_QUIET_NAN_BITS, NEGATIVE_QUIET_NAN_BITS,
                 POSITIVE_SIGNALING_NAN_BITS, NEGATIVE_SIGNALING_NAN_BITS]:
        atoms.append(bitcast[DType.float64](bits))

    for left in atoms:
        # A nonempty singleton must not evaluate its signaling NaN.
        observe(jj.Noun(List[Float64]([left])))
        for right in atoms:
            # Ordered pairs include NaN payload precedence, signed zeros,
            # inexact (1 minus a subnormal), and opposite finite overflow.
            observe(jj.Noun(List[Float64]([left, right])))
            observe(jj.Noun(List[Float64]([left, right, right, left])).with_shape([2, 2]))

    # Longer buffers exercise the vector loop and row boundaries separately.
    observe(jj.Noun(atoms.copy()))
    observe(jj.Noun(atoms.copy()).with_shape([2, len(atoms) // 2]))
    observe(jj.Noun(atoms.copy()).with_shape([1, len(atoms)]))
    observe(jj.Noun(atoms.copy()).with_shape([len(atoms), 1]))
    _ = external_call["prepare_flags", Int32](CLEAR_STATUS)
    print("Difference preserved Float64 bits, dimensions, and floating-point status.")
