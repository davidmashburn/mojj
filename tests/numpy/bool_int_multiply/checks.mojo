from std.collections import List
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, numpy_add, numpy_diff, numpy_multiply, numpy_subtract
from mojj.nouns import NounDType


def int_noun(values: List[Int], dims: List[Int]) raises -> Noun:
    return Noun(values).with_shape(dims)


def bool_noun(values: List[Bool], dims: List[Int]) raises -> Noun:
    return Noun(values).with_shape(dims)


def float_noun(values: List[Float64], dims: List[Int]) raises -> Noun:
    return Noun(values).with_shape(dims)


def equal(actual: Noun, expected: Noun) raises:
    assert_true(actual.dtype == NounDType.INT)
    assert_equal(actual.rank, expected.rank)
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.length(), expected.length())
    if actual.is_scalar():
        assert_equal(actual.as_int(), expected.as_int())
    else:
        assert_equal(actual.int_values, expected.int_values)


def product(mask: Noun, values: Noun, expected: Noun) raises:
    equal(numpy_multiply(mask, values), expected)
    equal(numpy_multiply(values, mask), expected)
    equal(Expr["numpy.multiply"].dyad(mask, values), expected)
    equal(Expr["numpy.multiply"].dyad(values, mask), expected)


def check(
    mask: Noun, values: Noun, expected: Noun, total: Noun,
    difference: Noun, reverse_difference: Noun,
) raises:
    product(mask, values, expected)
    equal(numpy_add(mask, values), total)
    equal(numpy_add(values, mask), total)
    equal(Expr["numpy.add"].dyad(mask, values), total)
    equal(Expr["numpy.add"].dyad(values, mask), total)
    equal(numpy_subtract(mask, values), difference)
    equal(numpy_subtract(values, mask), reverse_difference)
    equal(Expr["numpy.subtract"].dyad(mask, values), difference)
    equal(Expr["numpy.subtract"].dyad(values, mask), reverse_difference)


def equal_mask(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_bool())
    assert_equal(actual.rank, expected.rank)
    assert_equal(actual.dims(), expected.dims())
    if actual.is_scalar():
        assert_equal(actual.bool_value, expected.bool_value)
    else:
        assert_equal(actual.bool_values, expected.bool_values)


def check_bool(x: Noun, y: Noun, total: Noun, both: Noun) raises:
    equal_mask(numpy_add(x, y), total)
    equal_mask(numpy_add(y, x), total)
    equal_mask(Expr["numpy.add"].dyad(x, y), total)
    equal_mask(numpy_multiply(x, y), both)
    equal_mask(numpy_multiply(y, x), both)
    equal_mask(Expr["numpy.multiply"].dyad(y, x), both)
    with assert_raises():
        _ = numpy_subtract(x, y)
    with assert_raises():
        _ = Expr["numpy.subtract"].dyad(y, x)


def check_masks() raises:
    var x = bool_noun([True, False, False, True, True, False], [2, 3])
    var changed = bool_noun([True, False, False, True], [2, 2])
    equal_mask(numpy_diff(x), changed)
    equal_mask(Expr["numpy.diff axis _2"].monad(x), bool_noun([False, True, False], [1, 3]))
    equal_mask(numpy_diff(bool_noun([True], [1])), bool_noun([], [0]))
    equal_mask(numpy_diff(bool_noun([], [2, 0, 3]), 1), bool_noun([], [2, 0, 3]))
    equal_mask(Expr["numpy.multiply bind 1"].monad(x), x)
    var total = numpy_add(x, Noun(False))
    var product = numpy_multiply(Noun(True), x)
    var delta = numpy_diff(x)
    x.bool_values[0] = False
    assert_true(total.bool_values[0] and product.bool_values[0] and delta.bool_values[0])
    total.bool_values[0] = False
    assert_true(product.bool_values[0])
    with assert_raises(contains="at least one axis"):
        _ = numpy_diff(Noun(True))
    with assert_raises():
        _ = numpy_diff(x, 2)
    with assert_raises(contains="broadcast shape mismatch"):
        _ = numpy_add(x, bool_noun([True, False], [2]))
    with assert_raises(contains="broadcast shape mismatch"):
        _ = numpy_multiply(bool_noun([True, False], [2]), x)
    x.int_values.append(1)
    with assert_raises(contains="malformed Bool noun storage"):
        _ = numpy_diff(x)
    with assert_raises(contains="malformed Bool noun storage"):
        _ = numpy_multiply(x, Noun(True))
    with assert_raises(contains="malformed Bool noun storage"):
        _ = numpy_add(Noun(True), x)


def mismatch(mask: Noun, values: Noun) raises:
    reject(mask, values, "broadcast shape mismatch")


def reject(x: Noun, y: Noun, message: String = "Float64 or Int64 nouns of the same dtype") raises:
    with assert_raises(contains=message):
        _ = numpy_add(x, y)
    with assert_raises(contains=message):
        _ = numpy_add(y, x)
    with assert_raises(contains=message):
        _ = numpy_subtract(x, y)
    with assert_raises(contains=message):
        _ = numpy_subtract(y, x)
    with assert_raises(contains=message):
        _ = numpy_multiply(x, y)
    with assert_raises(contains=message):
        _ = numpy_multiply(y, x)
    with assert_raises(contains=message):
        _ = Expr["numpy.multiply"].dyad(x, y)
    with assert_raises(contains=message):
        _ = Expr["numpy.multiply"].dyad(y, x)


def check_contract() raises:
    check_masks()
    var values = int_noun([Int.MIN, Int.MAX, -3, 0], [4])
    var mask = bool_noun([True, False, True, False], [4])
    var expected = int_noun([Int.MIN, 0, -3, 0], [4])
    equal(Expr["(numpy.multiply bind 1) of numpy.multiply"].dyad(mask, values), expected)
    equal(Expr["1 bind numpy.multiply"].monad(values), values)
    equal(Expr["numpy.multiply bind 1"].monad(values), values)
    equal(Expr["0 bind numpy.multiply"].monad(values), int_noun([0, 0, 0, 0], [4]))
    equal(Expr["numpy.multiply bind 0"].monad(values), int_noun([0, 0, 0, 0], [4]))
    equal(Expr["numpy.multiply bind _9223372036854775808"].monad(mask),
          int_noun([Int.MIN, 0, Int.MIN, 0], [4]))
    assert_equal(Expr["numpy.multiply"].describe(), "numpy.multiply")
    # Results own their data, even for an all-true mask.
    var result = numpy_multiply(Noun(True), values)
    result.int_values[0] = 7
    equal(values, int_noun([Int.MIN, Int.MAX, -3, 0], [4]))
    values.int_values[1] = 8
    assert_equal(result.int_values[1], Int.MAX)
    var masked = numpy_multiply(mask, values)
    mask.bool_values[0] = False
    equal(masked, expected)
    assert_equal(mask.bool_values, List[Bool]([False, False, True, False]))

    # Preserve existing huge-empty handling without computing overflowing strides.
    product(bool_noun([], [Int.MAX, Int.MAX, 0]), Noun(Int.MIN),
          int_noun([], [Int.MAX, Int.MAX, 0]))
    product(Noun(False), int_noun([], [Int.MAX, Int.MAX, 0]),
          int_noun([], [Int.MAX, Int.MAX, 0]))

    var broken = Noun(True)
    broken.rank = -1
    reject(broken, Noun(2), "malformed Bool noun rank")
    broken = Noun(True)
    broken.bool_values.append(True)
    reject(broken, Noun(2), "malformed Bool noun storage")
    broken = Noun(True)
    broken.int_values.append(9)
    reject(broken, Noun(2), "malformed Bool noun storage")
    broken = bool_noun([], [0])
    broken.float_values.append(1.)
    reject(broken, int_noun([], [0]), "malformed Bool noun storage")
    broken = bool_noun([True], [1])
    broken._dimensions = [1]
    reject(broken, Noun(2), "malformed Bool noun shape")
    broken = bool_noun([True], [1, 1])
    broken._dimensions = [1, 2]
    reject(broken, Noun(2), "malformed Bool noun shape")
    broken._dimensions = [-1, 1]
    reject(broken, Noun(2), "shape axes must be nonnegative")
    broken._dimensions = [Int.MAX, 2]
    reject(broken, Noun(2), "shape atom count overflows Int")
    broken = Noun(2)
    broken.int_values.append(7)
    reject(Noun(False), broken, "malformed Int64 noun storage")
    broken = int_noun([], [0])
    broken.bool_values.append(False)
    reject(bool_noun([], [0]), broken, "malformed Int64 noun storage")
    broken = int_noun([2], [1, 1])
    broken._dimensions = [2, 1]
    reject(Noun(False), broken, "malformed Int64 noun shape")
    broken = Noun(True)
    broken.dtype = NounDType(42)
    reject(broken, Noun(2))
    with assert_raises(contains="requires two arguments"):
        _ = Expr["numpy.multiply"].monad(mask)
