"""NumPy-compatible Float64 hypot with trailing-axis broadcasting."""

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


def main() raises:
    comptime pos_zero = UInt64(0x0)
    comptime neg_zero = UInt64(0x8000000000000000)
    comptime quiet_nan = UInt64(0x7ff8000000000000)
    comptime pos_inf = UInt64(0x7ff0000000000000)
    comptime one = UInt64(0x3ff0000000000000)
    comptime neg_one = UInt64(0xbff0000000000000)
    comptime three = UInt64(0x4008000000000000)
    comptime four = UInt64(0x4010000000000000)
    comptime five = UInt64(0x4014000000000000)
    comptime two = UInt64(0x4000000000000000)

    assert_equal(Expr["numpy_hypot"].describe(), "numpy_hypot")

    check_bits(
        Expr["numpy_hypot"].dyad(
            noun(List[UInt64]([three]), List[Int]()),
            noun(List[UInt64]([four]), List[Int]()),
        ),
        five,
    )
    check_bits(
        Expr["numpy_hypot"].dyad(
            noun(List[UInt64]([four]), List[Int]()),
            noun(List[UInt64]([three]), List[Int]()),
        ),
        five,
    )

    for left_bits, right_bits in List[Tuple[UInt64, UInt64]]([
        (pos_zero, pos_zero),
        (pos_zero, neg_zero),
        (neg_zero, pos_zero),
        (neg_zero, neg_zero),
    ]):
        check_bits(
            Expr["numpy_hypot"].dyad(
                noun(List[UInt64]([left_bits]), List[Int]()),
                noun(List[UInt64]([right_bits]), List[Int]()),
            ),
            pos_zero,
        )

    check_bits(
        Expr["numpy_hypot"].dyad(
            noun(List[UInt64]([one]), List[Int]()),
            noun(List[UInt64]([neg_zero]), List[Int]()),
        ),
        one,
    )
    check_bits(
        Expr["numpy_hypot"].dyad(
            noun(List[UInt64]([neg_one]), List[Int]()),
            noun(List[UInt64]([pos_zero]), List[Int]()),
        ),
        one,
    )

    check_bits(
        Expr["numpy_hypot"].dyad(
            noun(List[UInt64]([pos_inf]), List[Int]()),
            noun(List[UInt64]([pos_zero]), List[Int]()),
        ),
        pos_inf,
    )
    check_bits(
        Expr["numpy_hypot"].dyad(
            noun(List[UInt64]([pos_inf]), List[Int]()),
            noun(List[UInt64]([quiet_nan]), List[Int]()),
        ),
        pos_inf,
    )

    var nan_left = Expr["numpy_hypot"].dyad(
        noun(List[UInt64]([quiet_nan]), List[Int]()),
        noun(List[UInt64]([one]), List[Int]()),
    )
    assert_true(isnan(nan_left.float_value))
    var nan_right = Expr["numpy_hypot"].dyad(
        noun(List[UInt64]([one]), List[Int]()),
        noun(List[UInt64]([quiet_nan]), List[Int]()),
    )
    assert_true(isnan(nan_right.float_value))
    var nan_both = Expr["numpy_hypot"].dyad(
        noun(List[UInt64]([quiet_nan]), List[Int]()),
        noun(List[UInt64]([quiet_nan]), List[Int]()),
    )
    assert_true(isnan(nan_both.float_value))

    var left = noun(List[UInt64]([three, three]), List[Int]([2, 1]))
    var right = noun(List[UInt64]([four, pos_zero]), List[Int]([2]))
    var broadcasted = Expr["numpy_hypot"].dyad(left, right)
    assert_equal(broadcasted.dims(), [2, 2])
    check_bits(Noun(broadcasted.float_values[0]), five)
    check_bits(Noun(broadcasted.float_values[1]), three)
    check_bits(Noun(broadcasted.float_values[2]), five)
    check_bits(Noun(broadcasted.float_values[3]), three)

    var empty_left = noun(List[UInt64](), List[Int]([0]))
    var empty_right = noun(List[UInt64](), List[Int]([0]))
    var empty = Expr["numpy_hypot"].dyad(empty_left, empty_right)
    assert_equal(empty.dims(), [0])
    assert_equal(len(empty.float_values), 0)

    var owned = Expr["numpy_hypot"].dyad(left, right)
    owned.float_values[0] = bitcast[DType.float64](UInt64(0xdeadbeef))
    assert_equal(bitcast[DType.uint64](left.float_values[0]), three)
    assert_equal(bitcast[DType.uint64](right.float_values[0]), four)

    with assert_raises(contains="numpy broadcast shape mismatch"):
        _ = Expr["numpy_hypot"].dyad(
            noun(List[UInt64]([one, two, UInt64(0x4008000000000000)]), List[Int]([3])),
            noun(List[UInt64]([one, two]), List[Int]([2])),
        )
    with assert_raises(contains="numpy_hypot requires two arguments"):
        _ = Expr["numpy_hypot"].monad(noun(List[UInt64]([one]), List[Int]()))
    with assert_raises(contains="Float64"):
        _ = Expr["numpy_hypot"].dyad(Noun(List[Int]([1, 2])), noun(List[UInt64]([one]), List[Int]()))
    comptime assert Expr["numpy_hypot axis 0"].ast.error != ""