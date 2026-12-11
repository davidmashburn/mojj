"""Shape-preserving inverse hyperbolic cosine of Float64 values, including signed zeros and non-finite values."""

from std.collections import List
from std.math import isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, numpy_acosh
from unary._checks import check


def check_float(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_float64() and actual.same_shape(expected))
    if actual.is_scalar():
        assert_equal(bitcast[DType.uint64](actual.float_value), bitcast[DType.uint64](expected.float_value))
    else:
        for i in range(expected.length()):
            assert_equal(bitcast[DType.uint64](actual.float_values[i]), bitcast[DType.uint64](expected.float_values[i]))


def main() raises:
    assert_equal(Expr["numpy.acosh"].describe(), "numpy.acosh")
    var xs = Noun(List[Float64]([1., 2.]))
    var two = numpy_acosh(Noun(2.))
    # NumPy's acosh(2) and system libm may differ by one ULP.
    check(
        "numpy.acosh",
        numpy_acosh(xs),
        Noun(List[Float64]([0., bitcast[DType.float64](UInt64(0x3ff5124271980435))])),
        1,
    )
    check_float(Expr["numpy.acosh"].monad(xs), numpy_acosh(xs))

    check_float(numpy_acosh(Noun(1.)), Noun(0.))
    assert_equal(bitcast[DType.uint64](numpy_acosh(Noun(1.)).float_value), UInt64(0))

    assert_true(isnan(numpy_acosh(Noun(-0.)).float_value))
    assert_true(isnan(numpy_acosh(Noun(0.)).float_value))

    check_float(
        numpy_acosh(Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000)))),
        Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000))),
    )

    assert_true(isnan(numpy_acosh(Noun(bitcast[DType.float64](UInt64(0xfff0000000000000)))).float_value))

    assert_true(isnan(numpy_acosh(Noun(-1.)).float_value))

    assert_true(two.float_value > 0.0)

    var nan_result = numpy_acosh(Noun(bitcast[DType.float64](UInt64(0x7ff8000000000000))))
    assert_true(isnan(nan_result.float_value))

    var matrix = Noun(List[Float64]([1., 2., 1., 2.])).with_shape([2, 2])
    var shaped = numpy_acosh(matrix)
    assert_equal(shaped.dims(), [2, 2])
    check_float(shaped, numpy_acosh(Noun(List[Float64]([1., 2., 1., 2.]))).with_shape([2, 2]))

    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    check_float(numpy_acosh(empty), empty)
    check_float(Expr["numpy.acosh"].monad(empty), empty)

    var owned = numpy_acosh(matrix)
    owned.float_values[0] = 99.
    assert_equal(matrix.float_values[0], 1.)

    with assert_raises(contains="numpy_acosh requires one argument"):
        _ = Expr["numpy.acosh"].dyad(matrix, matrix)
    comptime assert Expr["numpy.acosh axis 0"].ast.error != ""
    with assert_raises(contains="Float64"):
        _ = Expr["numpy.acosh"].monad(Noun(List[Int]([1, 2])))
