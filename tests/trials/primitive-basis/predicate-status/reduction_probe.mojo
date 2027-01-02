"""Float64 input bits and sticky status checks for reduction phrases."""

from std.benchmark import keep
from std.collections import List
from std.ffi import external_call
from std.memory import bitcast
from std.testing import assert_equal, assert_true

import mojj as jj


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


def special_atoms() -> List[Float64]:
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

    return atoms^


@no_inline
def retain(y: jj.Noun):
    if y.is_scalar():
        keep(y.float_value)
    for x in y.float_values:
        keep(x)


@no_inline
def compare[
    expected_word: StringLiteral, native: Bool, phrase: StringLiteral, optimize: Bool,
](y: jj.Noun, raised: Int32) raises:
    var before = external_call["prepare_flags", Int32](raised)
    var expected = jj.Expr[expected_word, optimize=native].monad(y)
    retain(expected)
    var after = external_call["read_flags", Int32]()

    var phrase_before = external_call["prepare_flags", Int32](raised)
    var actual = jj.Expr[phrase, optimize=optimize].monad(y)
    retain(actual)
    var phrase_after = external_call["read_flags", Int32]()

    var context = String(phrase) + " optimize=" + String(optimize)
    context += " raised=" + String(raised) + " dims=" + String(y.dims())
    for x in y.float_values:
        context += " " + String(bitcast[DType.uint64](x))
    assert_equal(phrase_before, before, context)
    assert_equal(phrase_after, after, context)
    assert_true(actual.is_float64(), context)
    assert_equal(actual.rank, expected.rank, context)
    assert_equal(actual.dims(), expected.dims(), context)
    assert_equal(actual.length(), expected.length(), context)
    if expected.is_scalar():
        assert_equal(bitcast[DType.uint64](actual.float_value),
                     bitcast[DType.uint64](expected.float_value), context)
    else:
        for i in range(expected.length()):
            assert_equal(bitcast[DType.uint64](actual.float_values[i]),
                         bitcast[DType.uint64](expected.float_values[i]), context)
