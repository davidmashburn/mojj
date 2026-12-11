"""NumPy-compatible Float64 arctan2 with trailing-axis broadcasting."""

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
    comptime neg_inf = UInt64(0xfff0000000000000)
    comptime one = UInt64(0x3ff0000000000000)
    comptime neg_one = UInt64(0xbff0000000000000)
    comptime pi = UInt64(0x400921fb54442d18)
    comptime neg_pi = UInt64(0xc00921fb54442d18)
    comptime half_pi = UInt64(0x3ff921fb54442d18)
    comptime neg_half_pi = UInt64(0xbff921fb54442d18)
    comptime quarter_pi = UInt64(0x3fe921fb54442d18)
    comptime neg_quarter_pi = UInt64(0xbfe921fb54442d18)
    comptime inf_inf = UInt64(0x4002d97c7f3321d2)
    comptime neg_inf_inf = UInt64(0xc002d97c7f3321d2)
    comptime two = UInt64(0x4000000000000000)

    assert_equal(Expr["numpy.arctan2"].describe(), "numpy.arctan2")

    for pair in List[Tuple[UInt64, UInt64, UInt64]]([
        (pos_zero, one, pos_zero),
        (neg_zero, one, neg_zero),
        (pos_zero, neg_one, pi),
        (neg_zero, neg_one, neg_pi),
        (one, pos_zero, half_pi),
        (one, neg_zero, half_pi),
        (neg_one, pos_zero, neg_half_pi),
        (neg_one, neg_zero, neg_half_pi),
        (pos_inf, pos_inf, quarter_pi),
        (neg_inf, pos_inf, neg_quarter_pi),
        (pos_inf, neg_inf, inf_inf),
        (neg_inf, neg_inf, neg_inf_inf),
    ]):
        check_bits(
            Expr["numpy.arctan2"].dyad(
                noun(List[UInt64]([pair[0]]), List[Int]()),
                noun(List[UInt64]([pair[1]]), List[Int]()),
            ),
            pair[2],
        )

    var nan_y = Expr["numpy.arctan2"].dyad(noun(List[UInt64]([quiet_nan]), List[Int]()), noun(List[UInt64]([one]), List[Int]()))
    assert_true(isnan(nan_y.float_value))
    var nan_x = Expr["numpy.arctan2"].dyad(noun(List[UInt64]([one]), List[Int]()), noun(List[UInt64]([quiet_nan]), List[Int]()))
    assert_true(isnan(nan_x.float_value))

    var left = noun(List[UInt64]([one, neg_one]), List[Int]([2, 1]))
    var right = noun(List[UInt64]([one, pos_zero]), List[Int]([2]))
    var broadcasted = Expr["numpy.arctan2"].dyad(left, right)
    assert_equal(broadcasted.dims(), [2, 2])
    check_bits(Noun(broadcasted.float_values[0]), quarter_pi)
    check_bits(Noun(broadcasted.float_values[1]), half_pi)
    check_bits(Noun(broadcasted.float_values[2]), neg_quarter_pi)
    check_bits(Noun(broadcasted.float_values[3]), neg_half_pi)

    var empty_left = noun(List[UInt64](), List[Int]([0]))
    var empty_right = noun(List[UInt64](), List[Int]([0]))
    var empty = Expr["numpy.arctan2"].dyad(empty_left, empty_right)
    assert_equal(empty.dims(), [0])
    assert_equal(len(empty.float_values), 0)

    var owned = Expr["numpy.arctan2"].dyad(left, right)
    owned.float_values[0] = bitcast[DType.float64](UInt64(0xdeadbeef))
    assert_equal(bitcast[DType.uint64](left.float_values[0]), one)
    assert_equal(bitcast[DType.uint64](right.float_values[0]), one)

    with assert_raises(contains="numpy broadcast shape mismatch"):
        _ = Expr["numpy.arctan2"].dyad(
            noun(List[UInt64]([one, two, UInt64(0x4008000000000000)]), List[Int]([3])),
            noun(List[UInt64]([one, two]), List[Int]([2])),
        )
    with assert_raises(contains="numpy_arctan2 requires two arguments"):
        _ = Expr["numpy.arctan2"].monad(noun(List[UInt64]([one]), List[Int]()))
    with assert_raises(contains="Float64"):
        _ = Expr["numpy.arctan2"].dyad(Noun(List[Int]([1, 2])), noun(List[UInt64]([one]), List[Int]()))
    comptime assert Expr["numpy.arctan2 axis 0"].ast.error != ""