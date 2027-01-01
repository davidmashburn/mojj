"""Compare minimum bits and floating-point status with native numpy.min."""

from std.benchmark import keep
from std.ffi import external_call
from std.memory import bitcast
from std.testing import assert_equal, assert_true

import mojj as jj


comptime PHRASE = "((min insert) numpy.copysign ((min insert) of (1.0 bind numpy.copysign))) of ravel"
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
def check[phrase: StringLiteral, optimize: Bool, written: Bool = False](y: jj.Noun, raised: Int32) raises:
    var expected_before = external_call["prepare_flags", Int32](raised)
    var expected: jj.Noun
    comptime if written:
        expected = jj.Expr[PHRASE, optimize=False].monad(y)
    else:
        expected = jj.numpy_min(y)
    keep(expected.float_value)
    var expected_after = external_call["read_flags", Int32]()

    var phrase_before = external_call["prepare_flags", Int32](raised)
    var actual = jj.Expr[phrase, optimize=optimize].monad(y)
    keep(actual.float_value)
    var phrase_after = external_call["read_flags", Int32]()

    var context = String(phrase) + " optimize=" + String(optimize)
    context += " raised=" + String(raised) + " dims=" + String(y.dims())
    if y.is_scalar():
        context += " " + String(bitcast[DType.uint64](y.float_value))
    else:
        for x in y.float_values:
            context += " " + String(bitcast[DType.uint64](x))
    assert_equal(phrase_before, expected_before, context)
    assert_equal(phrase_after, expected_after, context)
    assert_true(actual.is_float64() and actual.is_scalar(), context)
    assert_equal(bitcast[DType.uint64](actual.float_value),
                 bitcast[DType.uint64](expected.float_value), context)


def observe(y: jj.Noun, has_nan: Bool = False) raises:
    for raised in [CLEAR_STATUS, PRESET_STATUS]:
        check["numpy.min", False](y, raised)
        if has_nan:
            # The written folds can discard a NaN. Native minimum would quiet it.
            check[PHRASE, True, True](y, raised)
        else:
            check[PHRASE, False](y, raised)
            check[PHRASE, True](y, raised)


def main() raises:
    var magnitudes: List[UInt64] = [
        ZERO_BITS, LEAST_SUBNORMAL_BITS, LEAST_SUBNORMAL_BITS + 1,
        GREATEST_SUBNORMAL_BITS,
        LEAST_NORMAL_BITS, ONE_BITS, ONE_BITS + 1,
        GREATEST_FINITE_BITS, INFINITY_BITS,
    ]
    var atoms = List[Float64]()
    for bits in magnitudes:
        atoms.append(bitcast[DType.float64](bits))
        atoms.append(bitcast[DType.float64](bits | SIGN_BIT))
    var non_nan_count = len(atoms)
    for bits in [POSITIVE_QUIET_NAN_BITS, NEGATIVE_QUIET_NAN_BITS,
                 POSITIVE_SIGNALING_NAN_BITS, NEGATIVE_SIGNALING_NAN_BITS]:
        atoms.append(bitcast[DType.float64](bits))

    for i in range(len(atoms)):
        var x = atoms[i]
        var nan = i >= non_nan_count
        observe(jj.Noun(x), nan)
        observe(jj.Noun(List[Float64]([x])), nan)
        for j in range(len(atoms)):
            var y = atoms[j]
            # Both orders test close neighbors, zero ties and the first NaN.
            var has_nan = nan or j >= non_nan_count
            observe(jj.Noun(List[Float64]([x, y])), has_nan)
            observe(jj.Noun(List[Float64]([1., x, y, -0.])).with_shape([2, 2]), has_nan)

    observe(jj.Noun(List[Float64]([1., -0., 0., 2., 0., 3.])).with_shape([1, 2, 3]))
    _ = external_call["prepare_flags", Int32](CLEAR_STATUS)
    print("Whole-array minimum preserved Float64 bits and floating-point status.")
