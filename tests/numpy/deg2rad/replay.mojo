"""Shape-preserving degrees-to-radians of Float64 values, including signed zeros and non-finite values."""

from std.collections import List
from std.math import isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_false, assert_raises, assert_true

from mojj import Expr, Noun, numpy_deg2rad

comptime _Pi = bitcast[DType.float64](UInt64(0x400921fb54442d18))
comptime _HalfPi = bitcast[DType.float64](UInt64(0x3ff921fb54442d18))


def check_float(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_float64() and actual.same_shape(expected))
    if actual.is_scalar():
        assert_equal(bitcast[DType.uint64](actual.float_value), bitcast[DType.uint64](expected.float_value))
    else:
        for i in range(expected.length()):
            assert_equal(bitcast[DType.uint64](actual.float_values[i]), bitcast[DType.uint64](expected.float_values[i]))


def main() raises:
    assert_equal(Expr["numpy_deg2rad"].describe(), "numpy_deg2rad")

    assert_false(bitcast[DType.uint64](numpy_deg2rad(Noun(0.)).float_value) & UInt64(0x8000000000000000))
    assert_true(bitcast[DType.uint64](numpy_deg2rad(Noun(-0.)).float_value) & UInt64(0x8000000000000000))

    check_float(numpy_deg2rad(Noun(180.)), Noun(_Pi))
    check_float(numpy_deg2rad(Noun(-180.)), Noun(-_Pi))
    check_float(numpy_deg2rad(Noun(90.)), Noun(_HalfPi))

    check_float(
        numpy_deg2rad(Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000)))),
        Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000))),
    )
    check_float(
        numpy_deg2rad(Noun(bitcast[DType.float64](UInt64(0xfff0000000000000)))),
        Noun(bitcast[DType.float64](UInt64(0xfff0000000000000))),
    )

    var nan_result = numpy_deg2rad(Noun(bitcast[DType.float64](UInt64(0x7ff8000000000000))))
    assert_true(isnan(nan_result.float_value))

    var matrix = Noun(List[Float64]([180., -180., 90., -0.])).with_shape([2, 2])
    var shaped = numpy_deg2rad(matrix)
    assert_equal(shaped.dims(), [2, 2])
    check_float(
        shaped,
        Noun(List[Float64]([_Pi, -_Pi, _HalfPi, -0.])).with_shape([2, 2]),
    )

    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    check_float(numpy_deg2rad(empty), empty)
    check_float(Expr["numpy_deg2rad"].monad(empty), empty)

    var owned = numpy_deg2rad(matrix)
    owned.float_values[0] = 99.
    assert_equal(matrix.float_values[0], 180.)

    with assert_raises(contains="numpy_deg2rad requires one argument"):
        _ = Expr["numpy_deg2rad"].dyad(matrix, matrix)
    comptime assert Expr["numpy_deg2rad axis 0"].ast.error != ""
    with assert_raises(contains="Float64"):
        _ = Expr["numpy_deg2rad"].monad(Noun(List[Int]([1, 2])))