"""NumPy-compatible Float64 power with trailing-axis broadcasting."""

from std.collections import List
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
    comptime pos_inf = UInt64(0x7ff0000000000000)
    comptime neg_inf = UInt64(0xfff0000000000000)
    comptime one = UInt64(0x3ff0000000000000)
    comptime two = UInt64(0x4000000000000000)
    comptime half = UInt64(0x3fe0000000000000)
    comptime four = UInt64(0x4010000000000000)
    comptime neg_one = UInt64(0xbff0000000000000)
    comptime neg_two = UInt64(0xc000000000000000)
    comptime neg_eight = UInt64(0xc020000000000000)
    comptime quiet_nan = UInt64(0x7ff8000000000000)
    comptime signaling_nan = UInt64(0xfff3175ced3b817f)
    comptime payload_nan = UInt64(0x7ff8000000000021)
    comptime three = UInt64(0x4008000000000000)

    assert_equal(Expr["numpy_power"].describe(), "numpy_power")

    for pair in List[Tuple[UInt64, UInt64, UInt64]]([
        (pos_zero, pos_zero, one),
        (neg_zero, pos_zero, one),
        (pos_zero, one, pos_zero),
        (neg_zero, one, neg_zero),
        (neg_zero, two, pos_zero),
        (pos_zero, neg_one, pos_inf),
        (neg_zero, neg_one, neg_inf),
        (neg_one, one, neg_one),
        (neg_one, two, one),
        (neg_one, half, quiet_nan),
        (neg_two, two, four),
        (neg_two, three, neg_eight),
        (two, neg_one, half),
        (one, signaling_nan, one),
        (payload_nan, pos_zero, one),
        (pos_inf, pos_zero, one),
    ]):
        var actual = Expr["numpy_power"].dyad(
            noun(List[UInt64]([pair[0]]), List[Int]()),
            noun(List[UInt64]([pair[1]]), List[Int]()),
        )
        if pair[2] == quiet_nan:
            assert_true(actual.is_scalar())
            assert_equal(bitcast[DType.uint64](actual.float_value) & quiet_nan, quiet_nan)
        else:
            check_bits(actual, pair[2])

    var left = noun(List[UInt64]([one, two]), List[Int]([2, 1]))
    var right = noun(List[UInt64]([neg_one, pos_zero]), List[Int]([2]))
    var broadcasted = Expr["numpy_power"].dyad(left, right)
    assert_equal(broadcasted.dims(), [2, 2])
    check_bits(Noun(broadcasted.float_values[0]), one)
    check_bits(Noun(broadcasted.float_values[1]), one)
    check_bits(Noun(broadcasted.float_values[2]), half)
    check_bits(Noun(broadcasted.float_values[3]), one)

    var empty_left = noun(List[UInt64](), List[Int]([0]))
    var empty_right = noun(List[UInt64](), List[Int]([0]))
    var empty = Expr["numpy_power"].dyad(empty_left, empty_right)
    assert_equal(empty.dims(), [0])
    assert_equal(len(empty.float_values), 0)

    var owned = Expr["numpy_power"].dyad(left, right)
    owned.float_values[0] = bitcast[DType.float64](UInt64(0xdeadbeef))
    assert_equal(bitcast[DType.uint64](left.float_values[0]), one)
    assert_equal(bitcast[DType.uint64](right.float_values[0]), neg_one)

    with assert_raises(contains="numpy broadcast shape mismatch"):
        _ = Expr["numpy_power"].dyad(
            noun(List[UInt64]([one, two, half]), List[Int]([3])),
            noun(List[UInt64]([one, two]), List[Int]([2])),
        )
    with assert_raises(contains="numpy_power requires two arguments"):
        _ = Expr["numpy_power"].monad(noun(List[UInt64]([one]), List[Int]()))
    with assert_raises(contains="Float64"):
        _ = Expr["numpy_power"].dyad(Noun(List[Int]([1, 2])), noun(List[UInt64]([one]), List[Int]()))
    comptime assert Expr["numpy_power axis 0"].ast.error != ""