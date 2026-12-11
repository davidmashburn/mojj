"""Shape-preserving inverse hyperbolic sine of Float64 values, including signed zeros and non-finite values."""

from std.collections import List
from std.math import isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, numpy_asinh


def check_float(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_float64() and actual.same_shape(expected))
    if actual.is_scalar():
        assert_equal(bitcast[DType.uint64](actual.float_value), bitcast[DType.uint64](expected.float_value))
    else:
        for i in range(expected.length()):
            assert_equal(bitcast[DType.uint64](actual.float_values[i]), bitcast[DType.uint64](expected.float_values[i]))


def main() raises:
    assert_equal(Expr["numpy.asinh"].describe(), "numpy.asinh")
    var xs = Noun(List[Float64]([-1., -0., 0., 1.]))
    check_float(numpy_asinh(xs), Noun(List[Float64]([-0.881373587019543, -0., 0., 0.881373587019543])))
    check_float(Expr["numpy.asinh"].monad(xs), Noun(List[Float64]([-0.881373587019543, -0., 0., 0.881373587019543])))

    check_float(numpy_asinh(Noun(-0.)), Noun(-0.))
    check_float(numpy_asinh(Noun(0.)), Noun(0.))

    check_float(numpy_asinh(Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000)))), Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000))))

    check_float(numpy_asinh(Noun(bitcast[DType.float64](UInt64(0xfff0000000000000)))), Noun(bitcast[DType.float64](UInt64(0xfff0000000000000))))

    var pos = numpy_asinh(Noun(1.))
    check_float(numpy_asinh(Noun(-1.)), Noun(-pos.float_value))

    var nan_result = numpy_asinh(Noun(bitcast[DType.float64](UInt64(0x7ff8000000000000))))
    assert_true(isnan(nan_result.float_value))

    var matrix = Noun(List[Float64]([-1., -0., 0., 1.])).with_shape([2, 2])
    var shaped = numpy_asinh(matrix)
    assert_equal(shaped.dims(), [2, 2])
    check_float(shaped, Noun(List[Float64]([-0.881373587019543, -0., 0., 0.881373587019543])).with_shape([2, 2]))

    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    check_float(numpy_asinh(empty), empty)
    check_float(Expr["numpy.asinh"].monad(empty), empty)

    var owned = numpy_asinh(matrix)
    owned.float_values[0] = 99.
    assert_equal(matrix.float_values[0], -1.)

    with assert_raises(contains="numpy_asinh requires one argument"):
        _ = Expr["numpy.asinh"].dyad(matrix, matrix)
    comptime assert Expr["numpy.asinh axis 0"].ast.error != ""
    with assert_raises(contains="Float64"):
        _ = Expr["numpy.asinh"].monad(Noun(List[Int]([1, 2])))