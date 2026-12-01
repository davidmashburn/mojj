from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun
from mojj.diagonal import diagonal, diagonal_dot
from mojj.nouns import NounDType


def _bits(value: Float64) -> UInt64:
    return bitcast[DType.uint64, 1](value)


@no_inline
def _generic(x: Noun, y: Noun) raises -> Noun:
    return diagonal(Expr["+/ . *"].dyad(x, y))


def _assert_same(actual: Noun, expected: Noun) raises:
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.dims(), expected.dims())
    if expected.is_int():
        assert_equal(actual.as_ints(), expected.as_ints())
    elif expected.is_bool():
        assert_equal(actual.as_bools(), expected.as_bools())
    else:
        for i in range(expected.length()):
            assert_equal(_bits(actual.float_values[i]), _bits(expected.float_values[i]))


def _matrix(rows: Int, columns: Int, salt: Int) raises -> Noun:
    var values = List[Float64](capacity=rows * columns)
    for i in range(rows * columns):
        values.append(Float64((i * 17 + salt) % 101 - 50) / 31.7)
    return Noun.from_owned_float64(values^).with_shape([rows, columns])


def _test_extraction() raises:
    var ints = Noun(List[Int]([1, 2, 3, 4, 5, 6])).with_shape([2, 3])
    var extracted_ints = diagonal(ints)
    assert_true(extracted_ints.dtype == NounDType.INT)
    assert_equal(extracted_ints.dims(), List[Int]([2]))
    assert_equal(extracted_ints.as_ints(), List[Int]([1, 5]))
    assert_equal(diagonal(ints.with_shape([3, 2])).as_ints(), List[Int]([1, 4]))
    var singleton = Noun(7).with_shape([1, 1])
    assert_equal(diagonal(singleton).as_ints(), List[Int]([7]))

    var patterns: List[UInt64] = [0x8000000000000000, 0x7FF8000000000042,
        0x7FF0000000000044, 0x0000000000000001]
    var values = List[Float64]()
    for pattern in patterns:
        values.append(bitcast[DType.float64, 1](pattern))
    var floats = Noun.from_owned_float64(values^).with_shape([2, 2])
    var extracted_floats = diagonal(floats)
    assert_true(extracted_floats.dtype == NounDType.FLOAT64)
    assert_equal(_bits(extracted_floats.float_values[0]), patterns[0])
    assert_equal(_bits(extracted_floats.float_values[1]), patterns[3])
    var nan_diagonal = floats.with_shape([1, 4])
    nan_diagonal.float_values[0] = bitcast[DType.float64, 1](patterns[1])
    assert_equal(_bits(diagonal(nan_diagonal).float_values[0]), patterns[1])
    nan_diagonal.float_values[0] = bitcast[DType.float64, 1](patterns[2])
    assert_equal(_bits(diagonal(nan_diagonal).float_values[0]), patterns[2])

    var bools = Noun(List[Bool]([True, False, False, False, True, False])).with_shape([2, 3])
    var extracted_bools = diagonal(bools)
    assert_true(extracted_bools.dtype == NounDType.BOOL)
    assert_equal(extracted_bools.as_bools(), List[Bool]([True, True]))

    for columns in range(3):
        var empty_ints = Noun(List[Int]()).with_shape([0, columns])
        var empty_floats = Noun(List[Float64]()).with_shape([columns, 0])
        var empty_bools = Noun(List[Bool]()).with_shape([0, columns])
        assert_true(diagonal(empty_ints).dtype == NounDType.INT)
        assert_true(diagonal(empty_floats).dtype == NounDType.FLOAT64)
        assert_true(diagonal(empty_bools).dtype == NounDType.BOOL)
        assert_equal(diagonal(empty_ints).dims(), List[Int]([0]))
        assert_equal(diagonal(empty_floats).dims(), List[Int]([0]))
        assert_equal(diagonal(empty_bools).dims(), List[Int]([0]))
        _assert_same(diagonal(empty_ints.with_shape([columns, 0])), diagonal(empty_ints))
        _assert_same(diagonal(empty_floats.with_shape([0, columns])), diagonal(empty_floats))
        _assert_same(diagonal(empty_bools.with_shape([columns, 0])), diagonal(empty_bools))

    with assert_raises(contains="rank-two"):
        _ = diagonal(Noun(1))
    with assert_raises(contains="rank-two"):
        _ = diagonal(Noun(List[Int]([1, 2])))
    with assert_raises(contains="rank-two"):
        _ = diagonal(ints.with_shape([1, 2, 3]))

    # A missing off-diagonal atom is still malformed matrix storage.
    _ = ints.int_values.pop()
    _ = floats.float_values.pop()
    _ = bools.bool_values.pop()
    with assert_raises(contains="atom count"):
        _ = diagonal(ints)
    with assert_raises(contains="atom count"):
        _ = diagonal(floats)
    with assert_raises(contains="atom count"):
        _ = diagonal(bools)
    ints.int_values.append(6)
    ints.int_values.append(7)
    with assert_raises(contains="atom count"):
        _ = diagonal(ints)


def _test_finite_products() raises:
    var rows: List[Int] = [1, 2, 3, 5, 8]
    var widths: List[Int] = [1, 3, 2, 7, 8]
    var columns: List[Int] = [1, 4, 2, 3, 8]
    for index in range(len(rows)):
        var x = _matrix(rows[index], widths[index], 3)
        var y = _matrix(widths[index], columns[index], 7)
        _assert_same(diagonal_dot(x, y), _generic(x, y))

    # The sum is a right fold; a left fold produces one on this fixture.
    var cancellation = Noun(List[Float64]([1.0e16, -1.0e16, 1.])).with_shape([1, 3])
    var ones = Noun(List[Float64]([1., 1., 1.])).with_shape([3, 1])
    var cancelled = diagonal_dot(cancellation, ones)
    assert_equal(cancelled.as_floats(), List[Float64]([0.]))
    _assert_same(cancelled, _generic(cancellation, ones))

    # Separately rounded products sum to +0; a fused multiply-add yields -2^-54.
    var fma_left = Noun(List[Float64]([1.000000007450580596923828125, -1.])).with_shape([1, 2])
    var fma_right = Noun(List[Float64]([0.999999992549419403076171875, 1.])).with_shape([2, 1])
    var unfused = diagonal_dot(fma_left, fma_right)
    assert_equal(_bits(unfused.float_values[0]), UInt64(0))
    _assert_same(unfused, _generic(fma_left, fma_right))

    var negative_zero = Noun(List[Float64]([-0.])).with_shape([1, 1])
    var one = Noun(List[Float64]([1.])).with_shape([1, 1])
    assert_equal(_bits(diagonal_dot(negative_zero, one).float_values[0]), UInt64(0x8000000000000000))


def _test_exceptional_products() raises:
    # These are the competing-payload fixtures that broke the unguarded kernel.
    var patterns: List[UInt64] = [0x7FF8000000000042, 0xFFF8000000000043,
        0x7FF0000000000044, 0x7FF0000000000000, 0xFFF0000000000000,
        0x8000000000000000, 0x0000000000000001, 0x3FF0000000000000]
    for left_offset in range(len(patterns)):
        for right_offset in range(len(patterns)):
            var av = List[Float64]()
            var bv = List[Float64]()
            for i in range(6):
                av.append(bitcast[DType.float64, 1](patterns[(i + left_offset) % len(patterns)]))
                bv.append(bitcast[DType.float64, 1](patterns[(i + right_offset) % len(patterns)]))
            var x = Noun.from_owned_float64(av^).with_shape([2, 3])
            var y = Noun.from_owned_float64(bv^).with_shape([3, 2])
            _assert_same(diagonal_dot(x, y), _generic(x, y))

    # Finite inputs may create infinities or NaNs during products and sums.
    var overflow: List[Float64] = [1.0e308, -1.0e308, 2., -2., 0., -0.]
    for shift in range(len(overflow)):
        var av = List[Float64]()
        var bv = List[Float64]()
        for i in range(6):
            av.append(overflow[(i + shift) % len(overflow)])
            bv.append(overflow[(2 * i + shift) % len(overflow)])
        var x = Noun.from_owned_float64(av^).with_shape([2, 3])
        var y = Noun.from_owned_float64(bv^).with_shape([3, 2])
        _assert_same(diagonal_dot(x, y), _generic(x, y))

    var nan = bitcast[DType.float64, 1](patterns[0])
    var finite = Noun(List[Float64]([1., 2.])).with_shape([2, 1])
    var extra_column = Noun(List[Float64]([3., 4., nan])).with_shape([1, 3])
    var offdiagonal_nan = diagonal_dot(finite, extra_column)
    assert_equal(offdiagonal_nan.as_floats(), List[Float64]([3., 8.]))
    _assert_same(offdiagonal_nan, _generic(finite, extra_column))


def _test_generic_fallback() raises:
    var ints = Noun(List[Int]([1, 2, 3, 4])).with_shape([2, 2])
    var bools = Noun(List[Bool]([True, False, True, True])).with_shape([2, 2])
    var floats = _matrix(2, 2, 5)
    _assert_same(diagonal_dot(ints, ints), _generic(ints, ints))
    _assert_same(diagonal_dot(bools, bools), _generic(bools, bools))
    _assert_same(diagonal_dot(ints, floats), _generic(ints, floats))
    _assert_same(diagonal_dot(floats, bools), _generic(floats, bools))

    # Higher-rank inputs may still produce a rank-two product.
    var vector = Noun(List[Float64]([1., 2.]))
    var cube = _matrix(2, 4, 7).with_shape([2, 2, 2])
    _assert_same(diagonal_dot(vector, cube), _generic(vector, cube))
    with assert_raises(contains="rank-two"):
        _ = diagonal_dot(vector, vector)
    with assert_raises(contains="rank-two"):
        _ = diagonal_dot(Noun(2.), floats)

    var empty_left = _matrix(2, 0, 3)
    var empty_right = _matrix(0, 3, 7)
    _assert_same(diagonal_dot(empty_left, empty_right), _generic(empty_left, empty_right))
    _assert_same(diagonal_dot(_matrix(0, 2, 3), floats), _generic(_matrix(0, 2, 3), floats))
    _assert_same(diagonal_dot(floats, _matrix(2, 0, 7)), _generic(floats, _matrix(2, 0, 7)))
    var empty_int_left = Noun(List[Int]()).with_shape([2, 0])
    var empty_int_right = Noun(List[Int]()).with_shape([0, 3])
    var empty_bool_left = Noun(List[Bool]()).with_shape([2, 0])
    var empty_bool_right = Noun(List[Bool]()).with_shape([0, 3])
    _assert_same(diagonal_dot(empty_int_left, empty_int_right), _generic(empty_int_left, empty_int_right))
    _assert_same(diagonal_dot(empty_bool_left, empty_bool_right), _generic(empty_bool_left, empty_bool_right))

    # Desired diagonal cells fit in Int; an off-diagonal product overflows.
    var xi = Noun(List[Int]([Int.MAX, 1])).with_shape([2, 1])
    var yi = Noun(List[Int]([1, 2])).with_shape([1, 2])
    with assert_raises(contains="overflow"):
        _ = diagonal_dot(xi, yi)
    with assert_raises(contains="overflow"):
        _ = _generic(xi, yi)

    var right_short = _matrix(2, 3, 7)
    _ = right_short.float_values.pop()  # Only off-diagonal output needs this atom.
    with assert_raises(contains="noun index out of range"):
        _ = diagonal_dot(floats, right_short)
    with assert_raises(contains="noun index out of range"):
        _ = _generic(floats, right_short)
    var left_short = _matrix(3, 2, 7)
    _ = left_short.float_values.pop()
    with assert_raises(contains="noun index out of range"):
        _ = diagonal_dot(left_short, floats)
    with assert_raises(contains="noun index out of range"):
        _ = _generic(left_short, floats)
    var extra = floats.copy()
    extra.float_values.append(1.)
    _assert_same(diagonal_dot(floats, extra), _generic(floats, extra))
    with assert_raises(contains="contracted axes"):
        _ = diagonal_dot(floats, _matrix(3, 2, 7))


def main() raises:
    _test_extraction()
    _test_finite_products()
    _test_exceptional_products()
    _test_generic_fallback()
    print("diagonal dense tests passed")
