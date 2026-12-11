"""Shape-preserving reciprocal of Float64 values, including signed zeros and non-finite values."""

from std.collections import List
from std.math import isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, numpy_reciprocal


def check_float(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_float64() and actual.same_shape(expected))
    if actual.is_scalar():
        assert_equal(bitcast[DType.uint64](actual.float_value), bitcast[DType.uint64](expected.float_value))
    else:
        for i in range(expected.length()):
            assert_equal(bitcast[DType.uint64](actual.float_values[i]), bitcast[DType.uint64](expected.float_values[i]))


def main() raises:
    assert_equal(Expr["numpy.reciprocal"].describe(), "numpy.reciprocal")
    var pos_inf = bitcast[DType.float64](UInt64(0x7ff0000000000000))
    var neg_inf = bitcast[DType.float64](UInt64(0xfff0000000000000))
    var xs = Noun(List[Float64]([-2., -0., 0., 0.5, 2.]))
    var expected = Noun(List[Float64]([-0.5, neg_inf, pos_inf, 2., 0.5]))
    check_float(numpy_reciprocal(xs), expected)
    check_float(Expr["numpy.reciprocal"].monad(xs), expected)

    check_float(
        numpy_reciprocal(Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000)))),
        Noun(bitcast[DType.float64](UInt64(0x0000000000000000))),
    )
    check_float(
        numpy_reciprocal(Noun(bitcast[DType.float64](UInt64(0xfff0000000000000)))),
        Noun(bitcast[DType.float64](UInt64(0x8000000000000000))),
    )

    var nan_result = numpy_reciprocal(Noun(bitcast[DType.float64](UInt64(0x7ff8000000000000))))
    assert_true(isnan(nan_result.float_value))

    var matrix = Noun(List[Float64]([-2., -0., 0., 0.5])).with_shape([2, 2])
    var shaped = numpy_reciprocal(matrix)
    assert_equal(shaped.dims(), [2, 2])
    check_float(
        shaped,
        Noun(List[Float64]([-0.5, neg_inf, pos_inf, 2.])).with_shape([2, 2]),
    )

    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    check_float(numpy_reciprocal(empty), empty)
    check_float(Expr["numpy.reciprocal"].monad(empty), empty)

    var owned = numpy_reciprocal(matrix)
    owned.float_values[0] = 99.
    assert_equal(matrix.float_values[0], -2.)

    with assert_raises(contains="numpy_reciprocal requires one argument"):
        _ = Expr["numpy.reciprocal"].dyad(matrix, matrix)
    comptime assert Expr["numpy.reciprocal axis 0"].ast.error != ""
    with assert_raises(contains="Float64"):
        _ = Expr["numpy.reciprocal"].monad(Noun(List[Int]([1, 2])))