"""Shape-preserving sign of Float64 values, including signed zeros and NaN payloads."""

from std.collections import List
from std.math import isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from integer_unary_checks import check_int, reject_bool
from mojj import Expr, Noun, numpy_sign


def check_float(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_float64() and actual.same_shape(expected))
    if actual.is_scalar():
        assert_equal(bitcast[DType.uint64](actual.float_value), bitcast[DType.uint64](expected.float_value))
    else:
        for i in range(expected.length()):
            assert_equal(bitcast[DType.uint64](actual.float_values[i]), bitcast[DType.uint64](expected.float_values[i]))


def main() raises:
    assert_equal(Expr["numpy.sign"].describe(), "numpy.sign")
    var xs = Noun(List[Float64]([-2., -0., 0., 3.])).with_shape([2, 2])
    check_float(Expr["numpy.sign"].monad(xs), Noun(List[Float64]([-1., -0., 0., 1.])).with_shape([2, 2]))
    check_float(numpy_sign(xs), Noun(List[Float64]([-1., -0., 0., 1.])).with_shape([2, 2]))
    check_float(numpy_sign(Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000)))), Noun(1.))
    check_float(numpy_sign(Noun(bitcast[DType.float64](UInt64(0xfff0000000000000)))), Noun(-1.))
    var snan = bitcast[DType.float64](UInt64(0x7ff8000000000021))
    var signed = numpy_sign(Noun(snan))
    assert_true(isnan(signed.float_value))
    assert_equal(bitcast[DType.uint64](signed.float_value), UInt64(0x7ff8000000000021))

    var matrix = Noun(List[Float64]([1., -4., 5., 2.])).with_shape([2, 2])
    var shaped = numpy_sign(matrix)
    assert_equal(shaped.dims(), [2, 2])
    check_float(shaped, Noun(List[Float64]([1., -1., 1., 1.])).with_shape([2, 2]))

    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    check_float(numpy_sign(empty), empty)
    check_float(Expr["numpy.sign"].monad(empty), empty)

    var owned = numpy_sign(matrix)
    owned.float_values[0] = 99.
    assert_equal(matrix.float_values[0], 1.)

    with assert_raises(contains="numpy_sign requires one argument"):
        _ = Expr["numpy.sign"].dyad(matrix, matrix)
    comptime assert Expr["numpy.sign axis 0"].ast.error != ""
    check_int["numpy.sign", numpy_sign](
        [-1, -1, -1, -1, 0, 1, 1, 1]
    )
    reject_bool["numpy.sign", numpy_sign]()
    # Absolute wraps on the minimum. The next word must see an Int64.
    var wrapped = Expr["numpy.sign of numpy.absolute"].monad(Noun(Int.MIN))
    assert_equal(wrapped.as_int(), -1)
