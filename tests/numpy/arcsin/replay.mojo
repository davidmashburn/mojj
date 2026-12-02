"""Shape-preserving arcsine of Float64 values, including signed zeros and non-finite values."""

from std.collections import List
from std.math import isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, numpy_arcsin


def check_float(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_float64() and actual.same_shape(expected))
    if actual.is_scalar():
        assert_equal(bitcast[DType.uint64](actual.float_value), bitcast[DType.uint64](expected.float_value))
    else:
        for i in range(expected.length()):
            assert_equal(bitcast[DType.uint64](actual.float_values[i]), bitcast[DType.uint64](expected.float_values[i]))


def main() raises:
    assert_equal(Expr["numpy_arcsin"].describe(), "numpy_arcsin")
    var xs = Noun(List[Float64]([-1., -0.5, -0., 0., 0.5, 1.]))
    var half = numpy_arcsin(Noun(0.5))
    check_float(
        numpy_arcsin(xs),
        Noun(List[Float64]([
            bitcast[DType.float64](UInt64(0xbff921fb54442d18)),
            -half.float_value,
            -0.,
            0.,
            half.float_value,
            bitcast[DType.float64](UInt64(0x3ff921fb54442d18)),
        ])),
    )
    check_float(Expr["numpy_arcsin"].monad(xs), numpy_arcsin(xs))

    check_float(numpy_arcsin(Noun(-0.)), Noun(-0.))
    check_float(numpy_arcsin(Noun(0.)), Noun(0.))

    check_float(
        numpy_arcsin(Noun(1.)),
        Noun(bitcast[DType.float64](UInt64(0x3ff921fb54442d18))),
    )
    check_float(
        numpy_arcsin(Noun(-1.)),
        Noun(bitcast[DType.float64](UInt64(0xbff921fb54442d18))),
    )

    var pos = numpy_arcsin(Noun(0.5))
    check_float(numpy_arcsin(Noun(-0.5)), Noun(-pos.float_value))

    assert_true(isnan(numpy_arcsin(Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000)))).float_value))
    assert_true(isnan(numpy_arcsin(Noun(bitcast[DType.float64](UInt64(0xfff0000000000000)))).float_value))

    assert_true(isnan(numpy_arcsin(Noun(2.)).float_value))

    var nan_result = numpy_arcsin(Noun(bitcast[DType.float64](UInt64(0x7ff8000000000000))))
    assert_true(isnan(nan_result.float_value))

    var matrix = Noun(List[Float64]([-1., -0.5, -0., 0., 0.5, 1.])).with_shape([2, 3])
    var shaped = numpy_arcsin(matrix)
    assert_equal(shaped.dims(), [2, 3])
    check_float(shaped, numpy_arcsin(Noun(List[Float64]([-1., -0.5, -0., 0., 0.5, 1.]))).with_shape([2, 3]))

    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    check_float(numpy_arcsin(empty), empty)
    check_float(Expr["numpy_arcsin"].monad(empty), empty)

    var owned = numpy_arcsin(matrix)
    owned.float_values[0] = 99.
    assert_equal(matrix.float_values[0], -1.)

    with assert_raises(contains="numpy_arcsin requires one argument"):
        _ = Expr["numpy_arcsin"].dyad(matrix, matrix)
    comptime assert Expr["numpy_arcsin axis 0"].ast.error != ""
    with assert_raises(contains="Float64"):
        _ = Expr["numpy_arcsin"].monad(Noun(List[Int]([1, 2])))