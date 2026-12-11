"""Shape-preserving radians-to-degrees of Float64 values, including signed zeros and non-finite values."""

from std.collections import List
from std.math import isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_false, assert_raises, assert_true

from mojj import Expr, Noun, numpy_rad2deg

comptime _Pi = bitcast[DType.float64](UInt64(0x400921fb54442d18))
comptime _HalfPi = bitcast[DType.float64](UInt64(0x3ff921fb54442d18))
comptime _Degrees180 = bitcast[DType.float64](UInt64(0x4066800000000000))
comptime _Degrees90 = bitcast[DType.float64](UInt64(0x4056800000000000))


def check_float(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_float64() and actual.same_shape(expected))
    if actual.is_scalar():
        assert_equal(bitcast[DType.uint64](actual.float_value), bitcast[DType.uint64](expected.float_value))
    else:
        for i in range(expected.length()):
            assert_equal(bitcast[DType.uint64](actual.float_values[i]), bitcast[DType.uint64](expected.float_values[i]))


def main() raises:
    assert_equal(Expr["numpy.rad2deg"].describe(), "numpy.rad2deg")

    assert_false(bitcast[DType.uint64](numpy_rad2deg(Noun(0.)).float_value) & UInt64(0x8000000000000000))
    assert_true(bitcast[DType.uint64](numpy_rad2deg(Noun(-0.)).float_value) & UInt64(0x8000000000000000))

    check_float(numpy_rad2deg(Noun(_Pi)), Noun(_Degrees180))
    check_float(numpy_rad2deg(Noun(-_Pi)), Noun(-_Degrees180))
    check_float(numpy_rad2deg(Noun(_HalfPi)), Noun(_Degrees90))

    check_float(
        numpy_rad2deg(Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000)))),
        Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000))),
    )
    check_float(
        numpy_rad2deg(Noun(bitcast[DType.float64](UInt64(0xfff0000000000000)))),
        Noun(bitcast[DType.float64](UInt64(0xfff0000000000000))),
    )

    var nan_result = numpy_rad2deg(Noun(bitcast[DType.float64](UInt64(0x7ff8000000000000))))
    assert_true(isnan(nan_result.float_value))

    var matrix = Noun(List[Float64]([_Pi, -_Pi, _HalfPi, -0.])).with_shape([2, 2])
    var shaped = numpy_rad2deg(matrix)
    assert_equal(shaped.dims(), [2, 2])
    check_float(
        shaped,
        Noun(List[Float64]([_Degrees180, -_Degrees180, _Degrees90, -0.])).with_shape([2, 2]),
    )

    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    check_float(numpy_rad2deg(empty), empty)
    check_float(Expr["numpy.rad2deg"].monad(empty), empty)

    var owned = numpy_rad2deg(matrix)
    owned.float_values[0] = 99.
    assert_equal(matrix.float_values[0], bitcast[DType.float64](UInt64(0x400921fb54442d18)))

    with assert_raises(contains="numpy_rad2deg requires one argument"):
        _ = Expr["numpy.rad2deg"].dyad(matrix, matrix)
    comptime assert Expr["numpy.rad2deg axis 0"].ast.error != ""
    with assert_raises(contains="Float64"):
        _ = Expr["numpy.rad2deg"].monad(Noun(List[Int]([1, 2])))