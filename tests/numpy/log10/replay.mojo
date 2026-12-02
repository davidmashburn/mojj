"""Shape-preserving base-10 logarithm of Float64 values, including signed zeros and non-finite values."""

from std.collections import List
from std.math import isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, numpy_log10


def check_float(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_float64() and actual.same_shape(expected))
    if actual.is_scalar():
        assert_equal(bitcast[DType.uint64](actual.float_value), bitcast[DType.uint64](expected.float_value))
    else:
        for i in range(expected.length()):
            assert_equal(bitcast[DType.uint64](actual.float_values[i]), bitcast[DType.uint64](expected.float_values[i]))


def main() raises:
    assert_equal(Expr["numpy_log10"].describe(), "numpy_log10")
    var xs = Noun(List[Float64]([0.01, 0.1, 1., 10., 100.]))
    check_float(numpy_log10(xs), Noun(List[Float64]([-2., -1., 0., 1., 2.])))
    check_float(Expr["numpy_log10"].monad(xs), Noun(List[Float64]([-2., -1., 0., 1., 2.])))

    var neg_inf = Noun(bitcast[DType.float64](UInt64(0xfff0000000000000)))
    check_float(numpy_log10(Noun(-0.)), neg_inf)
    check_float(numpy_log10(Noun(0.)), neg_inf)

    var nan_result = numpy_log10(Noun(-1.))
    assert_true(isnan(nan_result.float_value))

    check_float(numpy_log10(Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000)))), Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000))))

    nan_result = numpy_log10(Noun(bitcast[DType.float64](UInt64(0xfff0000000000000))))
    assert_true(isnan(nan_result.float_value))

    nan_result = numpy_log10(Noun(bitcast[DType.float64](UInt64(0x7ff8000000000000))))
    assert_true(isnan(nan_result.float_value))

    var matrix = Noun(List[Float64]([0.01, 0.1, 1., 10.])).with_shape([2, 2])
    var shaped = numpy_log10(matrix)
    assert_equal(shaped.dims(), [2, 2])
    check_float(shaped, Noun(List[Float64]([-2., -1., 0., 1.])).with_shape([2, 2]))

    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    check_float(numpy_log10(empty), empty)
    check_float(Expr["numpy_log10"].monad(empty), empty)

    var owned = numpy_log10(matrix)
    owned.float_values[0] = 99.
    assert_equal(matrix.float_values[0], 0.01)

    with assert_raises(contains="numpy_log10 requires one argument"):
        _ = Expr["numpy_log10"].dyad(matrix, matrix)
    comptime assert Expr["numpy_log10 axis 0"].ast.error != ""
    with assert_raises(contains="Float64"):
        _ = Expr["numpy_log10"].monad(Noun(List[Int]([1, 2])))