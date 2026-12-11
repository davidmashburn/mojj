"""Distance to the next representable Float64 value, matching NumPy spacing."""

from std.collections import List
from std.math import isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, numpy_spacing

comptime _Subnormal = bitcast[DType.float64](UInt64(0x1))
comptime _QuietNan = bitcast[DType.float64](UInt64(0x7ff8000000000000))
comptime _SpacingOne = bitcast[DType.float64](UInt64(0x3cb0000000000000))
comptime _SpacingNegOne = bitcast[DType.float64](UInt64(0xbcb0000000000000))
comptime _TwoTo52 = bitcast[DType.float64](UInt64(0x4330000000000000))
comptime _PositiveOne = bitcast[DType.float64](UInt64(0x3ff0000000000000))


def check_float(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_float64() and actual.same_shape(expected))
    if actual.is_scalar():
        assert_equal(bitcast[DType.uint64](actual.float_value), bitcast[DType.uint64](expected.float_value))
    else:
        for i in range(expected.length()):
            assert_equal(bitcast[DType.uint64](actual.float_values[i]), bitcast[DType.uint64](expected.float_values[i]))


def main() raises:
    assert_equal(Expr["numpy.spacing"].describe(), "numpy.spacing")

    check_float(numpy_spacing(Noun(-0.)), Noun(_Subnormal))
    check_float(numpy_spacing(Noun(0.)), Noun(_Subnormal))

    check_float(numpy_spacing(Noun(1.)), Noun(_SpacingOne))
    check_float(numpy_spacing(Noun(-1.)), Noun(_SpacingNegOne))

    check_float(numpy_spacing(Noun(_TwoTo52)), Noun(_PositiveOne))

    check_float(numpy_spacing(Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000)))), Noun(_QuietNan))
    check_float(numpy_spacing(Noun(bitcast[DType.float64](UInt64(0xfff0000000000000)))), Noun(_QuietNan))

    var signaling = Noun(bitcast[DType.float64](UInt64(0x7ff8000000000021)))
    var nan_result = numpy_spacing(signaling)
    assert_true(isnan(nan_result.float_value))
    assert_equal(bitcast[DType.uint64](nan_result.float_value), UInt64(0x7ff8000000000021))

    var quiet = Noun(bitcast[DType.float64](UInt64(0x7ff8000000000000)))
    var quiet_result = numpy_spacing(quiet)
    assert_true(isnan(quiet_result.float_value))

    var matrix = Noun(List[Float64]([1., -1., 0., -0.])).with_shape([2, 2])
    var expected = Noun(List[Float64]([_SpacingOne, _SpacingNegOne, _Subnormal, _Subnormal])).with_shape([2, 2])
    var shaped = numpy_spacing(matrix)
    assert_equal(shaped.dims(), [2, 2])
    check_float(shaped, expected)
    check_float(Expr["numpy.spacing"].monad(matrix), expected)

    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    check_float(numpy_spacing(empty), empty)
    check_float(Expr["numpy.spacing"].monad(empty), empty)

    var owned = numpy_spacing(matrix)
    owned.float_values[0] = 99.
    assert_equal(matrix.float_values[0], 1.)

    with assert_raises(contains="numpy_spacing requires one argument"):
        _ = Expr["numpy.spacing"].dyad(matrix, matrix)
    comptime assert Expr["numpy.spacing axis 0"].ast.error != ""
    with assert_raises(contains="Float64"):
        _ = Expr["numpy.spacing"].monad(Noun(List[Int]([1, 2])))