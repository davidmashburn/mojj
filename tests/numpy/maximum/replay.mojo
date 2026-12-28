"""NumPy-compatible Float64 maximum with trailing-axis broadcasting."""

from std.collections import List
from std.math import isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun


def noun(bits: List[UInt64], dims: List[Int]) raises -> Noun:
    var values = List[Float64](capacity=len(bits))
    for pattern in bits:
        values.append(bitcast[DType.float64](pattern))
    return Noun(values^).with_shape(dims)


def check_bits(actual: Noun, expected_bits: UInt64) raises:
    assert_true(actual.is_scalar())
    assert_equal(bitcast[DType.uint64](actual.float_value), expected_bits)


def check_nan(actual: Noun) raises:
    assert_true(actual.is_scalar() and isnan(actual.float_value))


def check_maximum_from_minimum() raises:
    # Numeric inputs are sorted, with negative zero immediately before positive
    # zero. The Cartesian product tests both orders, including two unequal NaNs.
    var patterns = List[UInt64]([
        UInt64(0xfff0000000000000), UInt64(0xffefffffffffffff), UInt64(0xbff0000000000000),
        UInt64(0x8010000000000000), UInt64(0x8000000000000001), UInt64(0x8000000000000000),
        UInt64(0), UInt64(1), UInt64(0x0010000000000000), UInt64(0x3ff0000000000000),
        UInt64(0x7fefffffffffffff), UInt64(0x7ff0000000000000),
    ])
    var numbers = len(patterns)
    patterns.extend(List[UInt64]([
        UInt64(0x7ff8000000000001), UInt64(0xfff8000000000002),
        UInt64(0x7ff0000000000003), UInt64(0xfff0000000000004),
    ]))
    var n = len(patterns)
    var x = noun(patterns, [n, 1])
    var y = noun(patterns, [1, n])
    var direct = Expr["numpy.maximum"].dyad(x, y)
    comptime phrase = "numpy.negative of ((numpy.negative of left) numpy.minimum (numpy.negative of right))"
    var derived = Expr[phrase, optimize=False].dyad(x, y)
    var substituted = Expr[phrase].dyad(x, y)
    assert_equal(substituted.dims(), [n, n])
    assert_equal(direct.dims(), [n, n])
    assert_equal(derived.dims(), [n, n])
    for i in range(n):
        for j in range(n):
            var expected = patterns[max(i, j)]
            if i >= numbers or j >= numbers:
                expected = patterns[i if i >= numbers else j] | (UInt64(1) << 51)
            assert_equal(bitcast[DType.uint64](direct.float_values[i * n + j]), expected)
            assert_equal(bitcast[DType.uint64](derived.float_values[i * n + j]), expected)
            assert_equal(bitcast[DType.uint64](substituted.float_values[i * n + j]), expected)


def main() raises:
    check_maximum_from_minimum()
    comptime pos_zero = UInt64(0x0)
    comptime neg_zero = UInt64(0x8000000000000000)
    comptime quiet_nan = UInt64(0x7ff8000000000000)
    comptime pos_inf = UInt64(0x7ff0000000000000)
    comptime neg_inf = UInt64(0xfff0000000000000)
    comptime one = UInt64(0x3ff0000000000000)
    comptime two = UInt64(0x4000000000000000)
    comptime neg_one = UInt64(0xbff0000000000000)
    comptime neg_two = UInt64(0xc000000000000000)

    assert_equal(Expr["numpy.maximum"].describe(), "numpy.maximum")

    for pair in List[Tuple[UInt64, UInt64, UInt64]]([
        (pos_zero, neg_zero, pos_zero),
        (neg_zero, pos_zero, pos_zero),
        (neg_zero, neg_zero, neg_zero),
        (pos_zero, pos_zero, pos_zero),
    ]):
        check_bits(
            Expr["numpy.maximum"].dyad(
                noun(List[UInt64]([pair[0]]), List[Int]()),
                noun(List[UInt64]([pair[1]]), List[Int]()),
            ),
            pair[2],
        )

    check_bits(
        Expr["numpy.maximum"].dyad(noun(List[UInt64]([two]), List[Int]()), noun(List[UInt64]([one]), List[Int]())),
        two,
    )
    check_bits(
        Expr["numpy.maximum"].dyad(noun(List[UInt64]([one]), List[Int]()), noun(List[UInt64]([two]), List[Int]())),
        two,
    )
    check_bits(
        Expr["numpy.maximum"].dyad(noun(List[UInt64]([neg_one]), List[Int]()), noun(List[UInt64]([neg_two]), List[Int]())),
        neg_one,
    )
    check_bits(
        Expr["numpy.maximum"].dyad(noun(List[UInt64]([pos_inf]), List[Int]()), noun(List[UInt64]([one]), List[Int]())),
        pos_inf,
    )
    check_bits(
        Expr["numpy.maximum"].dyad(noun(List[UInt64]([one]), List[Int]()), noun(List[UInt64]([neg_inf]), List[Int]())),
        one,
    )

    check_nan(
        Expr["numpy.maximum"].dyad(noun(List[UInt64]([quiet_nan]), List[Int]()), noun(List[UInt64]([one]), List[Int]())),
    )
    check_nan(
        Expr["numpy.maximum"].dyad(noun(List[UInt64]([one]), List[Int]()), noun(List[UInt64]([quiet_nan]), List[Int]())),
    )

    var left = noun(List[UInt64]([one, UInt64(0x4008000000000000)]), List[Int]([2, 1]))
    var right = noun(List[UInt64]([two, UInt64(0x0)]), List[Int]([2]))
    var broadcasted = Expr["numpy.maximum"].dyad(left, right)
    assert_equal(broadcasted.dims(), [2, 2])
    check_bits(Noun(broadcasted.float_values[0]), two)
    check_bits(Noun(broadcasted.float_values[1]), one)
    check_bits(Noun(broadcasted.float_values[2]), UInt64(0x4008000000000000))
    check_bits(Noun(broadcasted.float_values[3]), UInt64(0x4008000000000000))

    var empty_left = noun(List[UInt64](), List[Int]([0]))
    var empty_right = noun(List[UInt64](), List[Int]([0]))
    var empty = Expr["numpy.maximum"].dyad(empty_left, empty_right)
    assert_equal(empty.dims(), [0])
    assert_equal(len(empty.float_values), 0)

    var owned = Expr["numpy.maximum"].dyad(left, right)
    owned.float_values[0] = bitcast[DType.float64](UInt64(0xdeadbeef))
    assert_equal(bitcast[DType.uint64](left.float_values[0]), one)
    assert_equal(bitcast[DType.uint64](right.float_values[0]), two)

    with assert_raises(contains="numpy broadcast shape mismatch"):
        _ = Expr["numpy.maximum"].dyad(
            noun(List[UInt64]([one, two, UInt64(0x4008000000000000)]), List[Int]([3])),
            noun(List[UInt64]([one, two]), List[Int]([2])),
        )
    with assert_raises(contains="numpy_maximum requires two arguments"):
        _ = Expr["numpy.maximum"].monad(noun(List[UInt64]([one]), List[Int]()))
    with assert_raises(contains="Float64"):
        _ = Expr["numpy.maximum"].dyad(Noun(List[Int]([1, 2])), noun(List[UInt64]([one]), List[Int]()))
    comptime assert Expr["numpy.maximum axis 0"].ast.error != ""