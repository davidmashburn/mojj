"""Shape-preserving hyperbolic sine of Float64 values, including signed zeros and non-finite values."""

from std.collections import List
from std.math import isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, numpy_sinh


def check_float(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_float64() and actual.same_shape(expected))
    if actual.is_scalar():
        assert_equal(bitcast[DType.uint64](actual.float_value), bitcast[DType.uint64](expected.float_value))
    else:
        for i in range(expected.length()):
            assert_equal(bitcast[DType.uint64](actual.float_values[i]), bitcast[DType.uint64](expected.float_values[i]))


def main() raises:
    assert_equal(Expr["numpy_sinh"].describe(), "numpy_sinh")
    var xs = Noun(List[Float64]([-1., -0., 0., 1.]))
    check_float(numpy_sinh(xs), Noun(List[Float64]([-1.1752011936438014, -0., 0., 1.1752011936438014])))
    check_float(Expr["numpy_sinh"].monad(xs), Noun(List[Float64]([-1.1752011936438014, -0., 0., 1.1752011936438014])))

    check_float(numpy_sinh(Noun(-0.)), Noun(-0.))
    check_float(numpy_sinh(Noun(0.)), Noun(0.))

    check_float(numpy_sinh(Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000)))), Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000))))

    check_float(numpy_sinh(Noun(bitcast[DType.float64](UInt64(0xfff0000000000000)))), Noun(bitcast[DType.float64](UInt64(0xfff0000000000000))))

    var pos = numpy_sinh(Noun(1.))
    check_float(numpy_sinh(Noun(-1.)), Noun(-pos.float_value))

    var nan_result = numpy_sinh(Noun(bitcast[DType.float64](UInt64(0x7ff8000000000000))))
    assert_true(isnan(nan_result.float_value))

    var matrix = Noun(List[Float64]([-1., -0., 0., 1.])).with_shape([2, 2])
    var shaped = numpy_sinh(matrix)
    assert_equal(shaped.dims(), [2, 2])
    check_float(shaped, Noun(List[Float64]([-1.1752011936438014, -0., 0., 1.1752011936438014])).with_shape([2, 2]))

    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    check_float(numpy_sinh(empty), empty)
    check_float(Expr["numpy_sinh"].monad(empty), empty)

    var owned = numpy_sinh(matrix)
    owned.float_values[0] = 99.
    assert_equal(matrix.float_values[0], -1.)

    with assert_raises(contains="numpy_sinh requires one argument"):
        _ = Expr["numpy_sinh"].dyad(matrix, matrix)
    comptime assert Expr["numpy_sinh axis 0"].ast.error != ""
    with assert_raises(contains="Float64"):
        _ = Expr["numpy_sinh"].monad(Noun(List[Int]([1, 2])))