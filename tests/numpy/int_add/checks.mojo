from std.collections import List
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, numpy_add, numpy_divide, numpy_multiply, numpy_subtract


def noun(values: List[Int], dims: List[Int]) raises -> Noun:
    return Noun(values).with_shape(dims)


def _check(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_int())
    assert_equal(actual.rank, expected.rank)
    assert_equal(actual.dims(), expected.dims())
    if actual.is_scalar():
        assert_equal(actual.as_int(), expected.as_int())
    else:
        assert_equal(actual.as_ints(), expected.as_ints())


def check(x: Noun, y: Noun, expected: Noun) raises:
    _check(numpy_add(x, y), expected)
    _check(Expr["numpy.add"].dyad(x, y), expected)


def arithmetic(x: Noun, y: Noun, total: Noun, difference: Noun, product: Noun) raises:
    check(x, y, total)
    _check(numpy_subtract(x, y), difference)
    _check(Expr["numpy.subtract"].dyad(x, y), difference)
    _check(numpy_multiply(x, y), product)
    _check(Expr["numpy.multiply"].dyad(x, y), product)


def mismatch(x: Noun, y: Noun) raises:
    with assert_raises(contains="broadcast shape mismatch"):
        _ = numpy_subtract(x, y)
    with assert_raises(contains="broadcast shape mismatch"):
        _ = numpy_multiply(x, y)
    with assert_raises(contains="broadcast shape mismatch"):
        _ = numpy_add(x, y)
    with assert_raises(contains="broadcast shape mismatch"):
        _ = Expr["numpy.add"].dyad(x, y)


def _reject_add_subtract(x: Noun, y: Noun) raises:
    with assert_raises(contains="Float64 or Int64 nouns of the same dtype"):
        _ = numpy_subtract(x, y)
    with assert_raises(contains="Float64 or Int64 nouns of the same dtype"):
        _ = numpy_add(x, y)
    with assert_raises(contains="Float64 or Int64 nouns of the same dtype"):
        _ = Expr["numpy.add"].dyad(x, y)


def _reject_pair(x: Noun, y: Noun) raises:
    _reject_add_subtract(x, y)
    with assert_raises(contains="Float64 or Int64 nouns of the same dtype"):
        _ = numpy_multiply(x, y)
    with assert_raises(contains="Float64 or Int64 nouns of the same dtype"):
        _ = Expr["numpy.multiply"].dyad(x, y)


def _reject_storage(x: Noun) raises:
    with assert_raises():
        _ = numpy_add(x, Noun(0))
    with assert_raises():
        _ = numpy_add(Noun(0), x)


def check_contract() raises:
    var x = noun([Int.MAX, -1], [2])
    _check(Expr["2 bind numpy.add"].monad(x), noun([Int.MIN + 1, 1], [2]))
    _check(Expr["numpy.add bind 2"].monad(x), noun([Int.MIN + 1, 1], [2]))
    # Literal one is Bool. Subtraction must respect binding order.
    _check(Expr["1 bind numpy.add"].monad(x), noun([Int.MIN, 0], [2]))
    _check(Expr["1 bind numpy.subtract"].monad(x), noun([1 - Int.MAX, 2], [2]))
    _check(Expr["numpy.subtract bind 1"].monad(x), noun([Int.MAX - 1, -2], [2]))
    with assert_raises(contains="overflow"):
        _ = Expr["+"].dyad(Noun(Int.MAX), Noun(1))
    _reject_pair(x, Noun(1.0))
    _reject_pair(Noun(1.0), x)
    with assert_raises():
        _ = numpy_subtract(Noun(True), Noun(False))
    _reject_pair(Noun(True), Noun(1.0))
    _reject_pair(Noun(1.0), Noun(True))
    _reject_pair(noun([], [0]), Noun(List[Float64]()))
    with assert_raises():
        _ = Expr["2 bind numpy.add"].monad(Noun(List[Float64]([1.0])))
    with assert_raises():
        _ = Expr["numpy.add bind 1.0"].monad(x)
    with assert_raises():
        _ = numpy_divide(x, x)

    var huge_empty = noun([], [Int.MAX, Int.MAX, 0])
    check(huge_empty, Noun(1), huge_empty)
    var broken = Noun(0)
    broken.rank = -1
    _reject_storage(broken)
    broken = Noun(0)
    broken.int_values.append(3)
    _reject_storage(broken)
    broken = noun([], [0])
    broken.float_values.append(3.0)
    _reject_storage(broken)
    broken = noun([], [0])
    broken.bool_values.append(False)
    _reject_storage(broken)
    broken = noun([0, 1], [2])
    broken._dimensions.append(2)
    _reject_storage(broken)
    broken = noun([0, 1], [1, 2])
    broken._dimensions = [2]
    _reject_storage(broken)
    broken._dimensions = [2, 2]
    _reject_storage(broken)
    broken._dimensions = [-1, 2]
    _reject_storage(broken)
    broken._dimensions = [Int.MAX, 2]
    _reject_storage(broken)
