"""NumPy default nan_to_num replacements for Float64 values."""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, numpy_nan_to_num

comptime _PosZero = bitcast[DType.float64](UInt64(0x0))
comptime _Subnormal = bitcast[DType.float64](UInt64(0x1))
comptime _LargestFinite = bitcast[DType.float64](UInt64(0x7fefffffffffffff))
comptime _MostNegativeFinite = bitcast[DType.float64](UInt64(0xffefffffffffffff))
comptime _QuietNan = bitcast[DType.float64](UInt64(0x7ff8000000000000))
comptime _SignalingPayload = bitcast[DType.float64](UInt64(0x7ff8000000000021))
comptime _PosInf = bitcast[DType.float64](UInt64(0x7ff0000000000000))
comptime _NegInf = bitcast[DType.float64](UInt64(0xfff0000000000000))


def check_float(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_float64() and actual.same_shape(expected))
    if actual.is_scalar():
        assert_equal(bitcast[DType.uint64](actual.float_value), bitcast[DType.uint64](expected.float_value))
    else:
        for i in range(expected.length()):
            assert_equal(bitcast[DType.uint64](actual.float_values[i]), bitcast[DType.uint64](expected.float_values[i]))


def main() raises:
    assert_equal(Expr["numpy.nan_to_num"].describe(), "numpy.nan_to_num")

    check_float(numpy_nan_to_num(Noun(-0.)), Noun(-0.))
    check_float(numpy_nan_to_num(Noun(0.)), Noun(0.))
    check_float(numpy_nan_to_num(Noun(_Subnormal)), Noun(_Subnormal))

    check_float(numpy_nan_to_num(Noun(_QuietNan)), Noun(_PosZero))
    check_float(numpy_nan_to_num(Noun(_SignalingPayload)), Noun(_PosZero))

    check_float(numpy_nan_to_num(Noun(_PosInf)), Noun(_LargestFinite))
    check_float(numpy_nan_to_num(Noun(_NegInf)), Noun(_MostNegativeFinite))

    check_float(numpy_nan_to_num(Noun(-1.5)), Noun(-1.5))

    var matrix = Noun(List[Float64]([_QuietNan, -1.5, _PosInf, _Subnormal])).with_shape([2, 2])
    var expected = Noun(List[Float64]([_PosZero, -1.5, _LargestFinite, _Subnormal])).with_shape([2, 2])
    var shaped = numpy_nan_to_num(matrix)
    assert_equal(shaped.dims(), [2, 2])
    check_float(shaped, expected)
    check_float(Expr["numpy.nan_to_num"].monad(matrix), expected)

    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    check_float(numpy_nan_to_num(empty), empty)
    check_float(Expr["numpy.nan_to_num"].monad(empty), empty)

    var owned = numpy_nan_to_num(matrix)
    owned.float_values[1] = 99.
    assert_equal(matrix.float_values[1], -1.5)

    with assert_raises(contains="numpy_nan_to_num requires one argument"):
        _ = Expr["numpy.nan_to_num"].dyad(matrix, matrix)
    comptime assert Expr["numpy.nan_to_num axis 0"].ast.error != ""
    with assert_raises(contains="Float64"):
        _ = Expr["numpy.nan_to_num"].monad(Noun(List[Int]([1, 2])))