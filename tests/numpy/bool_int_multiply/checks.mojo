from std.collections import List
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, numpy_add, numpy_multiply, numpy_subtract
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
