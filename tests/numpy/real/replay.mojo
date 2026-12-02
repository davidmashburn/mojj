"""Shape-preserving identity on real Float64 values, including signed zeros and non-finite values."""

from std.collections import List
from std.math import isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, numpy_real


def check_float(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_float64() and actual.same_shape(expected))
    if actual.is_scalar():
        assert_equal(bitcast[DType.uint64](actual.float_value), bitcast[DType.uint64](expected.float_value))
    else:
        for i in range(expected.length()):
            assert_equal(bitcast[DType.uint64](actual.float_values[i]), bitcast[DType.uint64](expected.float_values[i]))


def main() raises:
    assert_equal(Expr["numpy_real"].describe(), "numpy_real")
    var xs = Noun(List[Float64]([-2., -0., 0., 1.5]))
    check_float(numpy_real(xs), xs)
    check_float(Expr["numpy_real"].monad(xs), xs)

    var patterns: List[UInt64] = [
        0x0,
        0x8000000000000000,
        0x7ff0000000000000,
        0xfff0000000000000,
        0x7ff8000000000000,
        0x7ff8000000000021,
        0xfff8000000000000,
        0x1,
        0x8000000000000001,
    ]
    for pattern in patterns:
        var value = Noun(bitcast[DType.float64](pattern))
        check_float(numpy_real(value), value)
        check_float(Expr["numpy_real"].monad(value), value)

    var snan = Noun(bitcast[DType.float64](UInt64(0x7ff8000000000021)))
    check_float(numpy_real(snan), snan)
    assert_true(isnan(numpy_real(snan).float_value))

    var matrix = Noun(List[Float64]([-2., -0., 0., 1.5])).with_shape([2, 2])
    var shaped = numpy_real(matrix)
    assert_equal(shaped.dims(), [2, 2])
    check_float(shaped, matrix)

    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    check_float(numpy_real(empty), empty)
    check_float(Expr["numpy_real"].monad(empty), empty)

    var owned = numpy_real(matrix)
    owned.float_values[0] = 99.
    assert_equal(matrix.float_values[0], -2.)

    with assert_raises(contains="numpy_real requires one argument"):
        _ = Expr["numpy_real"].dyad(matrix, matrix)
    comptime assert Expr["numpy_real axis 0"].ast.error != ""
    with assert_raises(contains="Float64"):
        _ = Expr["numpy_real"].monad(Noun(List[Int]([1, 2])))