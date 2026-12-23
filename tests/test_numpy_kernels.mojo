from std.collections import List
from std.math import inf, isnan, nan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj.nouns import Noun, NounDType
from mojj import Expr, numpy_add, numpy_diff, numpy_divide, numpy_multiply, numpy_subtract, numpy_sum


def _array(values: List[Float64], dims: List[Int]) raises -> Noun:
    return Noun(values).with_shape(dims)


def _assert_array(value: Noun, dims: List[Int], data: List[Float64]) raises:
    assert_true(value.dtype == NounDType.FLOAT64)
    assert_equal(value.dims(), dims)
    assert_equal(value.as_floats(), data)


def _assert_positive_zero(value: Float64) raises:
    assert_equal(bitcast[DType.uint64](value), UInt64(0))


def test_add_broadcasting() raises:
    var left = _array([1., 2., 3., 4., 5., 6.], [2, 1, 3])
    var right = _array([10., 20., 30., 40.], [1, 4, 1])
    var expected: List[Float64] = [
        11., 12., 13., 21., 22., 23., 31., 32., 33., 41., 42., 43.,
        14., 15., 16., 24., 25., 26., 34., 35., 36., 44., 45., 46.,
    ]
    _assert_array(numpy_add(left, right), [2, 4, 3], expected)
    _assert_array(numpy_add(right, left), [2, 4, 3], expected)
    _assert_array(numpy_add(left, Noun(10.)), [2, 1, 3], [11., 12., 13., 14., 15., 16.])
    _assert_array(numpy_add(Noun(10.), left), [2, 1, 3], [11., 12., 13., 14., 15., 16.])
    _assert_array(
        numpy_add(left, Noun(List[Float64]([10., 20., 30.]))),
        [2, 1, 3], [11., 22., 33., 14., 25., 36.],
    )
    # Leading singleton axes are preserved, even when both operands have one atom.
    _assert_array(
        numpy_add(_array([2.], [1, 1, 1, 1]), Noun(3.)),
        [1, 1, 1, 1], [5.],
    )
    _assert_array(
        numpy_add(
            _array([1., 2., 3., 4.], [2, 1, 2, 1]),
            _array([10., 20., 30., 40., 50., 60.], [1, 3, 1, 2]),
        ),
        [2, 3, 2, 2],
        [11., 21., 12., 22., 31., 41., 32., 42., 51., 61., 52., 62.,
         13., 23., 14., 24., 33., 43., 34., 44., 53., 63., 54., 64.],
    )
    assert_equal(numpy_add(Noun(2.), Noun(3.)).as_float(), 5.)
    assert_equal(left.dims(), List[Int]([2, 1, 3]))
    assert_equal(left.as_floats(), List[Float64]([1., 2., 3., 4., 5., 6.]))
    with assert_raises(contains="broadcast shape mismatch"):
        _ = numpy_add(left, Noun(List[Float64]([1., 2.])))
    # A zero axis agrees only with zero or one; other zero axes do not mask errors.
    var empty = _array([], [2, 0, 3])
    _assert_array(numpy_add(empty, _array([1., 2., 3.], [1, 1, 3])), [2, 0, 3], [])
    with assert_raises(contains="broadcast shape mismatch"):
        _ = numpy_add(empty, _array([], [4, 0, 3]))


def test_alternating_broadcast_axes() raises:
    var left = Noun(List[Int]([5, 6, 7, 8, 9, 10])).with_shape([2, 1, 3, 1])
    var right = Noun(List[Int]([1, 2, 3, 4])).with_shape([2, 1, 2])
    var difference = numpy_subtract(left, right)
    assert_equal(difference.dims(), [2, 2, 3, 2])
    for i in range(2):
        for j in range(2):
            for k in range(3):
                for m in range(2):
                    var offset = ((i * 2 + j) * 3 + k) * 2 + m
                    assert_equal(difference.int_values[offset], 5 + 3 * i + k - (1 + 2 * j + m))


def test_diff_axes() raises:
    var y = _array([1., 3., 8., 10., 14., 20.], [2, 3])
    _assert_array(numpy_diff(y), [2, 2], [2., 5., 4., 6.])
    _assert_array(numpy_diff(y, 1), [2, 2], [2., 5., 4., 6.])
    _assert_array(numpy_diff(y, -2), [1, 3], [9., 11., 12.])
    var cube = _array([0., 1., 3., 6., 10., 15., 21., 28.], [2, 2, 2])
    _assert_array(numpy_diff(cube, 1), [2, 1, 2], [3., 5., 11., 13.])
    _assert_array(numpy_diff(cube, 0), [1, 2, 2], [10., 14., 18., 22.])
    _assert_array(numpy_diff(_array([1., 2.], [2, 1])), [2, 0], [])
    _assert_array(numpy_diff(_array([], [2, 0, 3]), 1), [2, 0, 3], [])
    with assert_raises(contains="at least one axis"):
        _ = numpy_diff(Noun(1.))
    with assert_raises(contains="axis out of range"):
        _ = numpy_diff(y, 2)
    with assert_raises(contains="axis out of range"):
        _ = numpy_diff(y, -3)
    with assert_raises(contains="axis out of range"):
        _ = numpy_diff(y, Int.MIN)


def test_sum_axes_and_empty_identity() raises:
    var y = _array([1., 2., 3., 4., 5., 6.], [2, 3])
    assert_equal(numpy_sum(y).as_float(), 21.)
    _assert_array(numpy_sum(y, 0), [3], [5., 7., 9.])
    _assert_array(numpy_sum(y, -1), [2], [6., 15.])
    var cube = _array([0., 1., 3., 6., 10., 15., 21., 28.], [2, 2, 2])
    _assert_array(numpy_sum(cube, 1), [2, 2], [3., 7., 31., 43.])
    _assert_array(numpy_sum(cube, -3), [2, 2], [10., 16., 24., 34.])
    assert_equal(numpy_sum(Noun(List[Float64]([2., 4.])), 0).as_float(), 6.)
    assert_equal(numpy_sum(Noun(5.), 0).as_float(), 5.)
    assert_equal(numpy_sum(Noun(5.), -1).as_float(), 5.)
    with assert_raises(contains="axis out of range"):
        _ = numpy_sum(Noun(5.), 1)
    with assert_raises(contains="axis out of range"):
        _ = numpy_sum(Noun(5.), -2)
    with assert_raises(contains="axis out of range"):
        _ = numpy_sum(y, 2)
    with assert_raises(contains="axis out of range"):
        _ = numpy_sum(y, Int.MIN)
    var empty = _array([], [2, 0, 3])
    _assert_positive_zero(numpy_sum(empty).as_float())
    _assert_array(numpy_sum(empty, 0), [0, 3], [])
    _assert_array(numpy_sum(empty, 1), [2, 3], [0., 0., 0., 0., 0., 0.])
    _assert_array(numpy_sum(empty, 2), [2, 0], [])
    _assert_positive_zero(numpy_sum(Noun(List[Float64]()), -1).as_float())


def test_huge_empty_shapes() raises:
    var empty = _array([], [Int.MAX, Int.MAX, 0])
    _assert_array(numpy_add(empty, Noun(1.)), [Int.MAX, Int.MAX, 0], [])
    _assert_array(numpy_diff(empty), [Int.MAX, Int.MAX, 0], [])
    _assert_array(numpy_diff(empty, 0), [Int.MAX - 1, Int.MAX, 0], [])
    _assert_array(numpy_sum(empty, 0), [Int.MAX, 0], [])
    _assert_positive_zero(numpy_sum(empty).as_float())
    with assert_raises(contains="shape atom count overflows Int"):
        _ = numpy_sum(empty, 2)
    var empty_rows = _array([], [0, Int.MAX, Int.MAX])
    _assert_array(numpy_sum(empty_rows, 1), [0, Int.MAX], [])
    _assert_array(numpy_diff(empty_rows, 1), [0, Int.MAX - 1, Int.MAX], [])
    with assert_raises(contains="storage byte count overflows Int"):
        _ = numpy_sum(_array([], [Int.MAX, 0]), 1)


def test_sum_rounding() raises:
    # Expected values were independently obtained with NumPy 2.5.5 Float64 sum.
    var lengths: List[Int] = [7, 8, 9, 15, 16, 127, 128, 129, 255, 256, 257, 8191, 8192, 8193, 10000]
    var expected: List[Float64] = [0., 4., 6., 8., 12., 108., 112., 120., 240., 240., 240., 8176., 8176., 8176., 9988.]
    for index in range(len(lengths)):
        var data = List[Float64](length=lengths[index], fill=1.0)
        data[0] = 1.0e16
        data[len(data) - 1] = -1.0e16
        var y = Noun.from_owned_float64(data^)
        assert_equal(numpy_sum(y).as_float(), expected[index])
        assert_equal(numpy_sum(y, -1).as_float(), expected[index])
        y.set_shape([1, lengths[index]])
        assert_equal(numpy_sum(y, 1).float_values[0], expected[index])
    var rows = _array([1.e16, 1., -1.e16, 1., 1.e16, 1., -1.e16, 1.], [2, 4])
    _assert_array(numpy_sum(rows, 1), [2], [1., 1.])
    assert_equal(numpy_sum(rows).as_float(), 0.)
    var columns = _array([1.e16, 1.e16, 1., 1., -1.e16, -1.e16, 1., 1.], [4, 2])
    _assert_array(numpy_sum(columns, 0), [2], [1., 1.])


def test_special_values_and_ownership() raises:
    var negative_zero = Noun(-0.)
    assert_equal(bitcast[DType.uint64](numpy_add(negative_zero, negative_zero).as_float()), UInt64(0x8000000000000000))
    _assert_positive_zero(numpy_sum(negative_zero).as_float())
    _assert_positive_zero(numpy_sum(negative_zero, -1).as_float())
    var zeros = _array([-0., -0., -0., -0.], [2, 2])
    _assert_positive_zero(numpy_sum(zeros).as_float())
    var summed = numpy_sum(zeros, 0)
    for index in range(summed.length()):
        _assert_positive_zero(summed.float_values[index])
    var infinity = inf[DType.float64]()
    var not_a_number = nan[DType.float64]()
    assert_true(isnan(numpy_sum(Noun(List[Float64]([infinity, -infinity]))).as_float()))
    assert_true(isnan(numpy_sum(Noun(List[Float64]([not_a_number, 1.]))).as_float()))
    assert_true(isnan(numpy_add(Noun(infinity), Noun(-infinity)).as_float()))
    assert_equal(numpy_sum(Noun(List[Float64]([1.e308, 1.e308]))).as_float(), infinity)
    assert_true(isnan(numpy_sum(Noun(List[Float64]([1.e308, 1.e308, -1.e308, -1.e308, 1., 1., 1., 1.]))).as_float()))
    assert_equal(numpy_add(Noun(1.e308), Noun(1.e308)).as_float(), infinity)
    assert_equal(numpy_diff(Noun(List[Float64]([-1.e308, 1.e308]))).float_values[0], infinity)
    assert_equal(numpy_sum(Noun(List[Float64]([5.e-324, 5.e-324]))).as_float(), 1.e-323)
    assert_equal(numpy_add(Noun(5.e-324), Noun(5.e-324)).as_float(), 1.e-323)
    for count in range(8, 130):
        var negative_zeros = List[Float64](length=count, fill=-0.)
        _assert_positive_zero(numpy_sum(Noun.from_owned_float64(negative_zeros^)).as_float())
    var deltas = numpy_diff(Noun(List[Float64]([0., -0., 0., infinity, infinity, not_a_number])))
    assert_equal(bitcast[DType.uint64](deltas.float_values[0]), UInt64(0x8000000000000000))
    _assert_positive_zero(deltas.float_values[1])
    assert_equal(deltas.float_values[2], infinity)
    assert_true(isnan(deltas.float_values[3]))
    assert_true(isnan(deltas.float_values[4]))
    var source = Noun(List[Float64]([1., 2., 3.]))
    var added = numpy_add(source, Noun(0.))
    added.float_values[0] = 99.
    assert_equal(source.float_values[0], 1.)
    source.float_values[1] = 17.
    assert_equal(added.float_values[1], 2.)
    var matrix = _array([1., 2., 4., 3., 5., 8.], [2, 3])
    var differences = numpy_diff(matrix)
    var totals = numpy_sum(matrix, 1)
    differences.float_values[0] = 99.
    totals.float_values[0] = 101.
    _assert_array(matrix, [2, 3], [1., 2., 4., 3., 5., 8.])
    matrix.float_values[4] = 0.
    _assert_array(differences, [2, 2], [99., 2., 2., 3.])
    _assert_array(totals, [2], [101., 16.])


def _check_int_sum(result: Noun, dims: List[Int], values: List[Int]) raises:
    assert_true(result.is_int())
    assert_equal(result.dims(), dims)
    if len(dims):
        assert_equal(result.int_values, values)
    else:
        assert_equal(result.as_int(), values[0])


def test_sum_integral() raises:
    var hi = Int.MAX
    var lo = Int.MIN
    var integers = Noun(List[Int]([hi, 1, lo, -1])).with_shape([2, 2])
    var mask = Noun(List[Bool]([True, True, False, True])).with_shape([2, 2])
    _check_int_sum(numpy_sum(integers), [], [-1])
    _check_int_sum(numpy_sum(mask), [], [3])
    _check_int_sum(numpy_sum(integers, keepdims=True), [1, 1], [-1])
    _check_int_sum(numpy_sum(mask, keepdims=True), [1, 1], [3])
    _check_int_sum(Expr["numpy.sum axis 0"].monad(integers), [2], [-1, 0])
    _check_int_sum(Expr["numpy.sum axis _1"].monad(integers), [2], [lo, hi])
    _check_int_sum(numpy_sum(mask, -2, keepdims=True), [1, 2], [1, 2])
    _check_int_sum(numpy_sum(integers, 1, keepdims=True), [2, 1], [lo, hi])
    _check_int_sum(Expr["numpy.sum axis 1"].monad(mask), [2], [2, 1])
    _check_int_sum(Expr["numpy.sum of numpy.absolute"].monad(integers), [], [1])
    _check_int_sum(Expr["numpy.sum of numpy.absolute"].monad(mask), [], [3])
    _check_int_sum(Expr["numpy.sum of numpy.signbit"].monad(
        Noun(List[Float64]([-0., 1., -1.]))), [], [2])
    var cube = Noun(List[Int]([1, 2, 3, 4, 5, 6, 7, 8])).with_shape([2, 2, 2])
    _check_int_sum(numpy_sum(cube, 1), [2, 2], [4, 6, 12, 14])
    var empty = Noun(List[Bool]()).with_shape([2, 0, 3])
    _check_int_sum(numpy_sum(empty, 1), [2, 3], [0, 0, 0, 0, 0, 0])
    _check_int_sum(numpy_sum(empty, 0), [0, 3], [])
    _check_int_sum(numpy_sum(Noun(List[Int]()), -1), [], [0])
    _check_int_sum(numpy_sum(Noun(List[Bool]())), [], [0])
    _check_int_sum(numpy_sum(Noun(True), 0, keepdims=True), [], [1])
    _check_int_sum(numpy_sum(Noun(False), -1), [], [0])
    _check_int_sum(numpy_sum(Noun(lo), -1, keepdims=True), [], [lo])
    with assert_raises():
        _ = numpy_sum(mask, -3)
    with assert_raises():
        _ = numpy_sum(Noun(lo), 1)
    with assert_raises():
        _ = numpy_sum(Noun(True), -2)
    var huge = Noun(List[Int]()).with_shape([0, Int.MAX, Int.MAX])
    _check_int_sum(numpy_sum(huge, 1), [0, Int.MAX], [])
    with assert_raises():
        _ = numpy_sum(huge, 0)
    var totals = numpy_sum(integers, 1)
    totals.int_values[0] = 0
    assert_equal(integers.int_values[0], hi)
    integers.bool_values.append(True)
    mask.int_values.append(2)
    with assert_raises():
        _ = numpy_sum(integers)
    with assert_raises():
        _ = numpy_sum(mask, 0)
    with assert_raises():
        _ = Expr["numpy.sum of numpy.absolute"].monad(integers)


def test_broadcast_expression() raises:
    var matrix = _array([-2., 4., 9., 8.], [2, 2])
    var row = Noun(List[Float64]([1., 2.]))
    comptime phrase = "(numpy.divide bind 2.0) of ((3.0 bind numpy.multiply) of numpy.subtract)"
    var expected = numpy_divide(numpy_multiply(Noun(3.), numpy_subtract(matrix, row)), Noun(2.))
    _assert_array(Expr[phrase].dyad(matrix, row), [2, 2], expected.as_floats())
    _assert_array(expected, [2, 2], [-4.5, 3., 12., 9.])
    assert_equal(Expr["numpy.subtract"].describe(), "numpy.subtract")
    assert_equal(Expr["numpy.multiply"].describe(), "numpy.multiply")
    assert_equal(Expr["numpy.divide"].describe(), "numpy.divide")
    with assert_raises(contains="requires two arguments"):
        _ = Expr["numpy.divide"].monad(matrix)


def _assert_invalid_float_pair_or_diff(y: Noun) raises:
    with assert_raises():
        _ = numpy_subtract(y, Noun(1.))
    with assert_raises():
        _ = numpy_multiply(Noun(1.), y)
    with assert_raises():
        _ = numpy_divide(y, Noun(1.))
    with assert_raises():
        _ = numpy_add(y, Noun(1.))
    with assert_raises():
        _ = numpy_add(Noun(1.), y)
    with assert_raises():
        _ = numpy_diff(y)


def _assert_invalid(y: Noun) raises:
    _assert_invalid_float_pair_or_diff(y)
    with assert_raises():
        _ = numpy_sum(y)
    with assert_raises():
        _ = numpy_sum(y, 0)


def test_public_field_validation() raises:
    # These valid scalar inputs support sum, but cannot broadcast with
    # Float64 or produce first differences.
    _assert_invalid_float_pair_or_diff(Noun(1))
    _assert_invalid_float_pair_or_diff(Noun(True))
    var invalid = Noun(1.)
    invalid.rank = -1
    _assert_invalid(invalid)
    invalid = Noun(1.)
    invalid.dtype = NounDType(42)
    _assert_invalid(invalid)
    invalid = Noun(1.)
    invalid.float_values.append(2.)
    _assert_invalid(invalid)
    invalid = Noun(List[Float64]([1., 2.]))
    invalid._dimensions = [2]
    _assert_invalid(invalid)
    invalid = Noun(List[Float64]([1., 2.]))
    invalid.rank = 3
    invalid._dimensions = [2, 1]
    _assert_invalid(invalid)
    invalid = _array([1., 2.], [1, 2])
    invalid._dimensions[0] = 2
    _assert_invalid(invalid)
    invalid = _array([1., 2.], [1, 2])
    invalid._dimensions[0] = -1
    _assert_invalid(invalid)
    invalid = _array([1., 2.], [1, 2])
    invalid._dimensions = [Int.MAX, 2]
    _assert_invalid(invalid)
    invalid = Noun(List[Float64]([1., 2.]))
    invalid.int_values.append(1)
    _assert_invalid(invalid)


def main() raises:
    test_add_broadcasting()
    test_alternating_broadcast_axes()
    test_broadcast_expression()
    test_diff_axes()
    test_sum_axes_and_empty_identity()
    test_huge_empty_shapes()
    test_sum_rounding()
    test_special_values_and_ownership()
    test_sum_integral()
    test_public_field_validation()
