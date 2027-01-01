"""Compare log-sigmoid bits and exception flags with the native Mojj word."""

from std.benchmark import keep
from std.ffi import external_call
from std.memory import bitcast
from std.testing import assert_equal, assert_true

import mojj as jj


comptime PHRASE = "(numpy.minimum bind (negate 0.0)) minus (numpy.log1p of numpy.exp of numpy.negative of numpy.absolute)"
comptime SIGN_BIT = UInt64(0x8000000000000000)


@no_inline
def retain(y: jj.Noun):
    if y.is_scalar():
        keep(y.float_value)
    else:
        for x in y.float_values:
            keep(x)


@no_inline
def check[word: StringLiteral, optimize: Bool, written: Bool = False](y: jj.Noun, raised: Int32) raises:
    var native_before = external_call["prepare_flags", Int32](raised)
    var expected: jj.Noun
    comptime if written:
        expected = jj.Expr[PHRASE, optimize=False].monad(y)
    else:
        expected = jj.scipy_special_log_expit(y)
    retain(expected)
    var native_after = external_call["read_flags", Int32]()

    var phrase_before = external_call["prepare_flags", Int32](raised)
    var actual = jj.Expr[word, optimize=optimize].monad(y)
    retain(actual)
    var phrase_after = external_call["read_flags", Int32]()

    var context = String(word) + " optimize=" + String(optimize)
    assert_equal(phrase_before, native_before, context)
    assert_equal(phrase_after, native_after, context)
    assert_true(actual.is_float64(), context)
    assert_equal(actual.rank, expected.rank, context)
    assert_equal(actual.dims(), expected.dims(), context)
    assert_equal(actual.length(), expected.length(), context)
    for i in range(expected.length()):
        assert_equal(bitcast[DType.uint64](actual.at(i).float_value),
                     bitcast[DType.uint64](expected.at(i).float_value), context)
    if y.length() == 0:
        assert_equal(native_after, native_before, context)


def observe[has_nan: Bool](y: jj.Noun) raises:
    # flags.c supplies either clear status or pre-existing INVALID | INEXACT.
    for raised in [Int32(0), Int32(1)]:
        comptime for mode in range(2):
            comptime optimize = mode == 1
            check["scipy.special.log_expit", optimize](y, raised)
            comptime if has_nan:
                # Compare the written subtraction to itself with lookup enabled.
                comptime if optimize:
                    check[PHRASE, True, True](y, raised)
            else:
                check[PHRASE, optimize](y, raised)


def main() raises:
    # Each bit pattern below also supplies its negative counterpart.
    var magnitudes: List[UInt64] = [
        0, 1,                                       # Zero, least subnormal.
        0x000fffffffffffff, 0x0010000000000000,       # Subnormal/normal inputs.
        0x3ff0000000000000, 0x3ff0000000000001,       # One and its neighbor.
        0x7fefffffffffffff, 0x7ff0000000000000,       # Largest finite, infinity.
        # Adjacent tail/rounding inputs from the existing softplus preflight.
        0x40874910d52d3051, 0x40874910d52d3052,
        0x40874910d52d3053, 0x40874910d52d3054,
        0x4086232bdd7abcd1, 0x4086232bdd7abcd2,
        0x4086232bdd7abcd3, 0x4086232bdd7abcd4,
        0x4040a2b23f3bab71, 0x4040a2b23f3bab72,
        0x4040a2b23f3bab73, 0x4040a2b23f3bab74,
        0x3c8fffffffffffff, 0x3c90000000000000,
    ]
    var values = List[Float64]()
    for bits in magnitudes:
        values.append(bitcast[DType.float64](bits))
        values.append(bitcast[DType.float64](bits | SIGN_BIT))
    for x in [0.125, 1., 8., 32., 40., 700., 710., 736., 744., 745., 746., 750., 1000.]:
        values.append(x)
        values.append(-x)
    for x in values:
        observe[False](jj.Noun(x))
        observe[False](jj.Noun(List[Float64]([x])))
    observe[False](jj.Noun(values.copy()))
    observe[False](jj.Noun(values.copy()).with_shape([2, len(values) // 2]))

    var nan_bits: List[UInt64] = [
        0x7ff8000000000041, 0xfff8000000000042,       # Signed quiet payloads.
        0x7ff0000000000035, 0xfff0000000000211,       # Signed signaling payloads.
    ]
    var nans = List[Float64]()
    for bits in nan_bits:
        var x = bitcast[DType.float64](bits)
        nans.append(x)
        observe[True](jj.Noun(x))
        observe[True](jj.Noun(List[Float64]([x])))
        # Exercise fallback when the NaN is not the first atom.
        observe[True](jj.Noun(List[Float64]([0., -1000., x, 1000.])).with_shape([2, 2]))
    observe[True](jj.Noun(nans.copy()))
    observe[True](jj.Noun(nans.copy()).with_shape([2, 2]))

    for dims in [List[Int]([0]), List[Int]([0, 3]), List[Int]([2, 0]), List[Int]([2, 0, 3])]:
        observe[False](jj.Noun(List[Float64]()).with_shape(dims))
    _ = external_call["prepare_flags", Int32](Int32(0))
    print("Log sigmoid preserved Float64 bits and floating-point status.")
