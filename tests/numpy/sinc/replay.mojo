"""Normalized sinc of Float64 values, including signed zeros and non-finite values."""

from std.collections import List
from std.math import isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, numpy_sinc

comptime _One = bitcast[DType.float64](UInt64(0x3ff0000000000000))


def check_float(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_float64() and actual.same_shape(expected))
    if actual.is_scalar():
        assert_equal(bitcast[DType.uint64](actual.float_value), bitcast[DType.uint64](expected.float_value))
    else:
        for i in range(expected.length()):
            assert_equal(bitcast[DType.uint64](actual.float_values[i]), bitcast[DType.uint64](expected.float_values[i]))


def main() raises:
    assert_equal(Expr["numpy_sinc"].describe(), "numpy_sinc")
    var xs = Noun(List[Float64]([-1., -0., 0., 1.]))
    var at_one = numpy_sinc(Noun(1.))
    var expected = Noun(List[Float64]([at_one.float_value, _One, _One, at_one.float_value]))
    check_float(numpy_sinc(xs), expected)
    check_float(Expr["numpy_sinc"].monad(xs), expected)

    check_float(numpy_sinc(Noun(-0.)), Noun(_One))
    check_float(numpy_sinc(Noun(0.)), Noun(_One))

    var pos_one = numpy_sinc(Noun(1.))
    check_float(numpy_sinc(Noun(-1.)), pos_one)

    check_float(numpy_sinc(Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000)))), Noun(bitcast[DType.float64](UInt64(0x7ff8000000000000))))
    check_float(numpy_sinc(Noun(bitcast[DType.float64](UInt64(0xfff0000000000000)))), Noun(bitcast[DType.float64](UInt64(0x7ff8000000000000))))

    var nan_result = numpy_sinc(Noun(bitcast[DType.float64](UInt64(0x7ff8000000000000))))
    assert_true(isnan(nan_result.float_value))

    var matrix = Noun(List[Float64]([-1., -0., 0., 1.])).with_shape([2, 2])
    var shaped = numpy_sinc(matrix)
    assert_equal(shaped.dims(), [2, 2])
    check_float(shaped, expected.with_shape([2, 2]))

    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    check_float(numpy_sinc(empty), empty)
    check_float(Expr["numpy_sinc"].monad(empty), empty)

    var owned = numpy_sinc(matrix)
    owned.float_values[0] = 99.
    assert_equal(matrix.float_values[0], -1.)

    with assert_raises(contains="numpy_sinc requires one argument"):
        _ = Expr["numpy_sinc"].dyad(matrix, matrix)
    comptime assert Expr["numpy_sinc axis 0"].ast.error != ""
    with assert_raises(contains="Float64"):
        _ = Expr["numpy_sinc"].monad(Noun(List[Int]([1, 2])))