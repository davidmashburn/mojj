"""Shape-preserving square of Float64 values, including signed zeros and non-finite values."""

from std.collections import List
from std.math import isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_false, assert_raises, assert_true

from integer_unary_checks import check_int, reject_bool
from mojj import Expr, Noun, numpy_square


def check_float(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_float64() and actual.same_shape(expected))
    if actual.is_scalar():
        assert_equal(bitcast[DType.uint64](actual.float_value), bitcast[DType.uint64](expected.float_value))
    else:
        for i in range(expected.length()):
            assert_equal(bitcast[DType.uint64](actual.float_values[i]), bitcast[DType.uint64](expected.float_values[i]))


def main() raises:
    assert_equal(Expr["numpy.square"].describe(), "numpy.square")
    var xs = Noun(List[Float64]([-2., -0., 0., 0.5, 2.]))
    var expected = Noun(List[Float64]([4., 0., 0., 0.25, 4.]))
    check_float(numpy_square(xs), expected)
    check_float(Expr["numpy.square"].monad(xs), expected)
    assert_false(bitcast[DType.uint64](numpy_square(Noun(-0.)).float_value) & UInt64(0x8000000000000000))
    assert_false(bitcast[DType.uint64](numpy_square(Noun(0.)).float_value) & UInt64(0x8000000000000000))

    check_float(numpy_square(Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000)))), Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000))))

    check_float(numpy_square(Noun(bitcast[DType.float64](UInt64(0xfff0000000000000)))), Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000))))

    var nan_result = numpy_square(Noun(bitcast[DType.float64](UInt64(0x7ff8000000000000))))
    assert_true(isnan(nan_result.float_value))

    var matrix = Noun(List[Float64]([-2., -0., 0., 0.5])).with_shape([2, 2])
    var shaped = numpy_square(matrix)
    assert_equal(shaped.dims(), [2, 2])
    check_float(shaped, Noun(List[Float64]([4., 0., 0., 0.25])).with_shape([2, 2]))

    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    check_float(numpy_square(empty), empty)
    check_float(Expr["numpy.square"].monad(empty), empty)

    var owned = numpy_square(matrix)
    owned.float_values[0] = 99.
    assert_equal(matrix.float_values[0], -2.)

    with assert_raises(contains="numpy_square requires one argument"):
        _ = Expr["numpy.square"].dyad(matrix, matrix)
    comptime assert Expr["numpy.square axis 0"].ast.error != ""
    check_int["numpy.square", numpy_square](
        [0, 18014398509481985, -9223372036709301616, 9, 0, 4, 18014398509481985, 1]
    )
    reject_bool["numpy.square", numpy_square]()
