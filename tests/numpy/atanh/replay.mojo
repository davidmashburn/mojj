"""Shape-preserving inverse hyperbolic tangent of Float64 values, including signed zeros and non-finite values."""

from std.collections import List
from std.math import isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, numpy_atanh
from unary._checks import check


def check_float(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_float64() and actual.same_shape(expected))
    if actual.is_scalar():
        assert_equal(bitcast[DType.uint64](actual.float_value), bitcast[DType.uint64](expected.float_value))
    else:
        for i in range(expected.length()):
            assert_equal(bitcast[DType.uint64](actual.float_values[i]), bitcast[DType.uint64](expected.float_values[i]))


def main() raises:
    assert_equal(Expr["numpy_atanh"].describe(), "numpy_atanh")
    var xs = Noun(List[Float64]([-1., -0.5, -0., 0., 0.5, 1.]))
    check(
        "numpy_atanh",
        numpy_atanh(xs),
        Noun(List[Float64]([
            bitcast[DType.float64](UInt64(0xfff0000000000000)),
            bitcast[DType.float64](UInt64(0xbfe193ea7aad030b)),
            -0.,
            0.,
            bitcast[DType.float64](UInt64(0x3fe193ea7aad030b)),
            bitcast[DType.float64](UInt64(0x7ff0000000000000)),
        ])),
        1,
    )
    check_float(Expr["numpy_atanh"].monad(xs), numpy_atanh(xs))

    check_float(numpy_atanh(Noun(-0.)), Noun(-0.))
    check_float(numpy_atanh(Noun(0.)), Noun(0.))

    # Out-of-domain inputs yield a quiet NaN of either sign.
    comptime quiet_nan_mask = UInt64(0x7ff8000000000000)
    var infinity_bits: List[UInt64] = [0x7ff0000000000000, 0xfff0000000000000]
    for bits in infinity_bits:
        var invalid = numpy_atanh(Noun(bitcast[DType.float64](bits))).float_value
        assert_equal(bitcast[DType.uint64](invalid) & quiet_nan_mask, quiet_nan_mask)

    var pos = numpy_atanh(Noun(0.5))
    check_float(numpy_atanh(Noun(-0.5)), Noun(-pos.float_value))

    var nan_result = numpy_atanh(Noun(bitcast[DType.float64](UInt64(0x7ff8000000000000))))
    assert_true(isnan(nan_result.float_value))

    var matrix = Noun(List[Float64]([-0.5, -0., 0., 0.5])).with_shape([2, 2])
    var shaped = numpy_atanh(matrix)
    assert_equal(shaped.dims(), [2, 2])
    check_float(shaped, numpy_atanh(Noun(List[Float64]([-0.5, -0., 0., 0.5]))).with_shape([2, 2]))

    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    check_float(numpy_atanh(empty), empty)
    check_float(Expr["numpy_atanh"].monad(empty), empty)

    var owned = numpy_atanh(matrix)
    owned.float_values[0] = 99.
    assert_equal(matrix.float_values[0], -0.5)

    with assert_raises(contains="numpy_atanh requires one argument"):
        _ = Expr["numpy_atanh"].dyad(matrix, matrix)
    comptime assert Expr["numpy_atanh axis 0"].ast.error != ""
    with assert_raises(contains="Float64"):
        _ = Expr["numpy_atanh"].monad(Noun(List[Int]([1, 2])))
