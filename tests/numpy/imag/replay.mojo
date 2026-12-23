"""Shape-preserving imaginary part on real Float64 values is always positive zero."""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from integer_unary_checks import check_int
from mojj.numpy_unary import UnaryRegistry
from mojj import Expr, Noun, numpy_imag

comptime _PosZero = bitcast[DType.float64](UInt64(0x0))


def check_float(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_float64() and actual.same_shape(expected))
    if actual.is_scalar():
        assert_equal(bitcast[DType.uint64](actual.float_value), bitcast[DType.uint64](expected.float_value))
    else:
        for i in range(expected.length()):
            assert_equal(bitcast[DType.uint64](actual.float_values[i]), bitcast[DType.uint64](expected.float_values[i]))


def main() raises:
    assert_equal(Expr["numpy.imag"].describe(), "numpy.imag")
    var pos_zero = Noun(_PosZero)
    var patterns: List[UInt64] = [
        0x0,
        0x8000000000000000,
        0x7ff0000000000000,
        0xfff0000000000000,
        0x7ff8000000000000,
        0x7ff8000000000021,
        0xfff8000000000000,
        0xfff3175ced3b817f,
        0x1,
        0x8000000000000001,
    ]
    for pattern in patterns:
        var value = Noun(bitcast[DType.float64](pattern))
        check_float(numpy_imag(value), pos_zero)
        check_float(Expr["numpy.imag"].monad(value), pos_zero)
    check_float(numpy_imag(Noun(1.0)), pos_zero)
    check_float(Expr["numpy.imag"].monad(Noun(1.0)), pos_zero)
    check_float(numpy_imag(Noun(-1.0)), pos_zero)
    check_float(Expr["numpy.imag"].monad(Noun(-1.0)), pos_zero)

    var xs = Noun(List[Float64]([-2., -0., 0., 1.5]))
    var expected_vector = Noun(List[Float64]([0., 0., 0., 0.]))
    check_float(numpy_imag(xs), expected_vector)
    check_float(Expr["numpy.imag"].monad(xs), expected_vector)

    var matrix = Noun(List[Float64]([-2., -0., 0., 1.5])).with_shape([2, 2])
    var shaped = numpy_imag(matrix)
    assert_equal(shaped.dims(), [2, 2])
    check_float(shaped, Noun(List[Float64]([0., 0., 0., 0.])).with_shape([2, 2]))

    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    check_float(numpy_imag(empty), empty)
    check_float(Expr["numpy.imag"].monad(empty), empty)

    var owned = numpy_imag(matrix)
    owned.float_values[0] = 99.
    assert_equal(matrix.float_values[0], -2.)

    with assert_raises(contains="numpy_imag requires one argument"):
        _ = Expr["numpy.imag"].dyad(matrix, matrix)
    comptime assert Expr["numpy.imag axis 0"].ast.error != ""
    check_int["numpy.imag", numpy_imag](List[Int](length=8, fill=0))
    var flags = Noun(List[Bool]([True, False, True, True])).with_shape([2, 2])
    for y in [Noun(True), Noun(False), flags.copy(), Noun(List[Bool]()).with_shape([0, 3])]:
        for result in [
            numpy_imag(y), Expr["numpy.imag"].monad(y),
            UnaryRegistry.run(UnaryRegistry.index("numpy.imag"), y),
        ]:
            assert_true(result.is_bool() and result.same_shape(y))
            for i in range(result.length()):
                assert_true(not result.at(i).as_bool())
    assert_true(flags.bool_values[0])
    flags.int_values.append(1)
    with assert_raises(contains="malformed Bool"):
        _ = numpy_imag(flags)