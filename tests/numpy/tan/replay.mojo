"""Shape-preserving tangent of Float64 values, including signed zeros and non-finite values."""

from std.collections import List
from std.math import isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_false, assert_raises, assert_true

from mojj import Expr, Noun, numpy_tan


def check_float(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_float64() and actual.same_shape(expected))
    if actual.is_scalar():
        assert_equal(bitcast[DType.uint64](actual.float_value), bitcast[DType.uint64](expected.float_value))
    else:
        for i in range(expected.length()):
            assert_equal(bitcast[DType.uint64](actual.float_values[i]), bitcast[DType.uint64](expected.float_values[i]))


def main() raises:
    assert_equal(Expr["numpy.tan"].describe(), "numpy.tan")
    var xs = Noun(List[Float64]([-1., -0., 0., 1.]))
    var one = numpy_tan(Noun(1.))
    check_float(
        numpy_tan(xs),
        Noun(List[Float64]([
            -one.float_value,
            -0.,
            0.,
            one.float_value,
        ])),
    )
    check_float(Expr["numpy.tan"].monad(xs), numpy_tan(xs))

    check_float(numpy_tan(Noun(-0.)), Noun(-0.))
    check_float(numpy_tan(Noun(0.)), Noun(0.))
    assert_true(bitcast[DType.uint64](numpy_tan(Noun(-0.)).float_value) & UInt64(0x8000000000000000))
    assert_false(bitcast[DType.uint64](numpy_tan(Noun(0.)).float_value) & UInt64(0x8000000000000000))

    assert_true(isnan(numpy_tan(Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000)))).float_value))
    assert_true(isnan(numpy_tan(Noun(bitcast[DType.float64](UInt64(0xfff0000000000000)))).float_value))

    var pos = numpy_tan(Noun(1.))
    check_float(numpy_tan(Noun(-1.)), Noun(-pos.float_value))
    assert_equal(
        bitcast[DType.uint64](numpy_tan(Noun(-1.)).float_value),
        bitcast[DType.uint64](-pos.float_value),
    )

    var nan_result = numpy_tan(Noun(bitcast[DType.float64](UInt64(0x7ff8000000000000))))
    assert_true(isnan(nan_result.float_value))

    var matrix = Noun(List[Float64]([-1., -0., 0., 1.])).with_shape([2, 2])
    var shaped = numpy_tan(matrix)
    assert_equal(shaped.dims(), [2, 2])
    check_float(shaped, numpy_tan(Noun(List[Float64]([-1., -0., 0., 1.]))).with_shape([2, 2]))

    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    check_float(numpy_tan(empty), empty)
    check_float(Expr["numpy.tan"].monad(empty), empty)

    var owned = numpy_tan(matrix)
    owned.float_values[0] = 99.
    assert_equal(matrix.float_values[0], -1.)

    with assert_raises(contains="numpy_tan requires one argument"):
        _ = Expr["numpy.tan"].dyad(matrix, matrix)
    comptime assert Expr["numpy.tan axis 0"].ast.error != ""
    with assert_raises(contains="Float64"):
        _ = Expr["numpy.tan"].monad(Noun(List[Int]([1, 2])))