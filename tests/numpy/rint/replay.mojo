"""Shape-preserving round-half-to-even of Float64 values, including signed zeros and non-finite values."""

from std.collections import List
from std.math import isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, numpy_rint


def check_float(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_float64() and actual.same_shape(expected))
    if actual.is_scalar():
        assert_equal(bitcast[DType.uint64](actual.float_value), bitcast[DType.uint64](expected.float_value))
    else:
        for i in range(expected.length()):
            assert_equal(bitcast[DType.uint64](actual.float_values[i]), bitcast[DType.uint64](expected.float_values[i]))


def main() raises:
    assert_equal(Expr["numpy.rint"].describe(), "numpy.rint")
    var xs = Noun(List[Float64]([-1.5, -1., -0., 0., 1.5, 2.5, -2.5]))
    check_float(numpy_rint(xs), Noun(List[Float64]([-2., -1., -0., 0., 2., 2., -2.])))
    check_float(Expr["numpy.rint"].monad(xs), Noun(List[Float64]([-2., -1., -0., 0., 2., 2., -2.])))

    check_float(numpy_rint(Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000)))), Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000))))
    check_float(numpy_rint(Noun(bitcast[DType.float64](UInt64(0xfff0000000000000)))), Noun(bitcast[DType.float64](UInt64(0xfff0000000000000))))
    var snan = bitcast[DType.float64](UInt64(0x7ff8000000000021))
    var nan_result = numpy_rint(Noun(snan))
    assert_true(isnan(nan_result.float_value))
    assert_equal(bitcast[DType.uint64](nan_result.float_value), UInt64(0x7ff8000000000021))

    var matrix = Noun(List[Float64]([2.5, 1.5, -2.5, -1.5])).with_shape([2, 2])
    var shaped = numpy_rint(matrix)
    assert_equal(shaped.dims(), [2, 2])
    check_float(shaped, Noun(List[Float64]([2., 2., -2., -2.])).with_shape([2, 2]))

    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    check_float(numpy_rint(empty), empty)
    check_float(Expr["numpy.rint"].monad(empty), empty)

    var owned = numpy_rint(matrix)
    owned.float_values[0] = 99.
    assert_equal(matrix.float_values[0], 2.5)

    with assert_raises(contains="numpy_rint requires one argument"):
        _ = Expr["numpy.rint"].dyad(matrix, matrix)
    comptime assert Expr["numpy.rint axis 0"].ast.error != ""
    with assert_raises(contains="Float64"):
        _ = Expr["numpy.rint"].monad(Noun(List[Int]([1, 2])))