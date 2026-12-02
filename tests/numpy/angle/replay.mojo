"""Real-valued NumPy angle on Float64, matching np.angle for real inputs."""

from std.collections import List
from std.math import isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, numpy_angle

comptime _Pi = bitcast[DType.float64](UInt64(0x400921fb54442d18))
comptime _PosZero = bitcast[DType.float64](UInt64(0x0))
comptime _QuietNan = bitcast[DType.float64](UInt64(0x7ff8000000000000))
comptime _PayloadNan = bitcast[DType.float64](UInt64(0x7ff8000000000021))
comptime _NegNan = bitcast[DType.float64](UInt64(0xfff8000000000000))


def check_float(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_float64() and actual.same_shape(expected))
    if actual.is_scalar():
        assert_equal(bitcast[DType.uint64](actual.float_value), bitcast[DType.uint64](expected.float_value))
    else:
        for i in range(expected.length()):
            assert_equal(bitcast[DType.uint64](actual.float_values[i]), bitcast[DType.uint64](expected.float_values[i]))


def main() raises:
    assert_equal(Expr["numpy_angle"].describe(), "numpy_angle")

    check_float(numpy_angle(Noun(0.)), Noun(_PosZero))
    check_float(numpy_angle(Noun(1.)), Noun(_PosZero))
    check_float(numpy_angle(Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000)))), Noun(_PosZero))

    check_float(numpy_angle(Noun(-0.)), Noun(_Pi))
    check_float(numpy_angle(Noun(-1.)), Noun(_Pi))
    check_float(numpy_angle(Noun(bitcast[DType.float64](UInt64(0xfff0000000000000)))), Noun(_Pi))

    var quiet_result = numpy_angle(Noun(_QuietNan))
    assert_true(isnan(quiet_result.float_value))
    assert_equal(bitcast[DType.uint64](quiet_result.float_value), UInt64(0x7ff8000000000000))

    var payload_result = numpy_angle(Noun(_PayloadNan))
    assert_true(isnan(payload_result.float_value))
    assert_equal(bitcast[DType.uint64](payload_result.float_value), UInt64(0x7ff8000000000021))

    var neg_nan_result = numpy_angle(Noun(_NegNan))
    assert_true(isnan(neg_nan_result.float_value))
    assert_equal(bitcast[DType.uint64](neg_nan_result.float_value), UInt64(0xfff8000000000000))

    var matrix = Noun(List[Float64]([0., 1., -0., -1.])).with_shape([2, 2])
    var expected = Noun(List[Float64]([_PosZero, _PosZero, _Pi, _Pi])).with_shape([2, 2])
    var shaped = numpy_angle(matrix)
    assert_equal(shaped.dims(), [2, 2])
    check_float(shaped, expected)
    check_float(Expr["numpy_angle"].monad(matrix), expected)

    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    check_float(numpy_angle(empty), empty)
    check_float(Expr["numpy_angle"].monad(empty), empty)

    var owned = numpy_angle(matrix)
    owned.float_values[0] = 99.
    assert_equal(matrix.float_values[0], 0.)

    with assert_raises(contains="numpy_angle requires one argument"):
        _ = Expr["numpy_angle"].dyad(matrix, matrix)
    comptime assert Expr["numpy_angle axis 0"].ast.error != ""
    with assert_raises(contains="Float64"):
        _ = Expr["numpy_angle"].monad(Noun(List[Int]([1, 2])))