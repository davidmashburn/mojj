"""Shape-preserving identity on Float64 values, including signed zeros and non-finite values."""

from std.collections import List
from std.math import isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from integer_unary_checks import check_int, reject_bool
from mojj import Expr, Noun, numpy_conjugate


def check_float(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_float64() and actual.same_shape(expected))
    if actual.is_scalar():
        assert_equal(bitcast[DType.uint64](actual.float_value), bitcast[DType.uint64](expected.float_value))
    else:
        for i in range(expected.length()):
            assert_equal(bitcast[DType.uint64](actual.float_values[i]), bitcast[DType.uint64](expected.float_values[i]))


def main() raises:
    assert_equal(Expr["numpy.conjugate"].describe(), "numpy.conjugate")
    var xs = Noun(List[Float64]([-2., -0., 0., 1.5]))
    check_float(numpy_conjugate(xs), xs)
    check_float(Expr["numpy.conjugate"].monad(xs), xs)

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
        check_float(numpy_conjugate(value), value)
        check_float(Expr["numpy.conjugate"].monad(value), value)

    var snan = Noun(bitcast[DType.float64](UInt64(0x7ff8000000000021)))
    check_float(numpy_conjugate(snan), snan)
    assert_true(isnan(numpy_conjugate(snan).float_value))

    var matrix = Noun(List[Float64]([-2., -0., 0., 1.5])).with_shape([2, 2])
    var shaped = numpy_conjugate(matrix)
    assert_equal(shaped.dims(), [2, 2])
    check_float(shaped, matrix)

    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    check_float(numpy_conjugate(empty), empty)
    check_float(Expr["numpy.conjugate"].monad(empty), empty)

    var owned = numpy_conjugate(matrix)
    owned.float_values[0] = 99.
    assert_equal(matrix.float_values[0], -2.)

    with assert_raises(contains="numpy_conjugate requires one argument"):
        _ = Expr["numpy.conjugate"].dyad(matrix, matrix)
    comptime assert Expr["numpy.conjugate axis 0"].ast.error != ""
    check_int["numpy.conjugate", numpy_conjugate](
        [Int.MIN, -9007199254740993, -3037000500, -3, 0, 2, 9007199254740993, Int.MAX]
    )
    reject_bool["numpy.conjugate", numpy_conjugate]()