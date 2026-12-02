"""NumPy-compatible Float64 heaviside with trailing-axis broadcasting."""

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
    comptime quiet_nan = UInt64(0x7ff8000000000000)
    comptime payload_nan = UInt64(0x7ff8000000000021)
    comptime neg_nan = UInt64(0xfff8000000000000)
    comptime pos_inf = UInt64(0x7ff0000000000000)
    comptime neg_inf = UInt64(0xfff0000000000000)
    comptime one = UInt64(0x3ff0000000000000)
    comptime pos_subnormal = UInt64(0x0000000000000001)
    comptime neg_subnormal = UInt64(0x8000000000000001)
    comptime half = UInt64(0x3fe0000000000000)

    assert_equal(Expr["numpy_heaviside"].describe(), "numpy_heaviside")

    for pair in List[Tuple[UInt64, UInt64, UInt64]]([
        (payload_nan, one, quiet_nan),
        (neg_nan, one, quiet_nan),
        (quiet_nan, half, quiet_nan),
        (pos_subnormal, quiet_nan, one),
        (pos_inf, neg_zero, one),
        (one, payload_nan, one),
        (neg_subnormal, payload_nan, pos_zero),
        (neg_inf, pos_inf, pos_zero),
        (pos_zero, neg_zero, neg_zero),
        (neg_zero, pos_zero, pos_zero),
        (pos_zero, pos_inf, pos_inf),
        (neg_zero, neg_inf, neg_inf),
        (pos_zero, payload_nan, payload_nan),
        (neg_zero, neg_nan, neg_nan),
    ]):
        check_bits(
            Expr["numpy_heaviside"].dyad(
                noun(List[UInt64]([pair[0]]), List[Int]()),
                noun(List[UInt64]([pair[1]]), List[Int]()),
            ),
            pair[2],
        )

    var left = noun(List[UInt64]([one, pos_zero]), List[Int]([2, 1]))
    var right = noun(List[UInt64]([half, quiet_nan]), List[Int]([2]))
    var broadcasted = Expr["numpy_heaviside"].dyad(left, right)
    assert_equal(broadcasted.dims(), [2, 2])
    check_bits(Noun(broadcasted.float_values[0]), one)
    check_bits(Noun(broadcasted.float_values[1]), one)
    check_bits(Noun(broadcasted.float_values[2]), half)
    check_bits(Noun(broadcasted.float_values[3]), quiet_nan)

    var empty_left = noun(List[UInt64](), List[Int]([0]))
    var empty_right = noun(List[UInt64](), List[Int]([0]))
    var empty = Expr["numpy_heaviside"].dyad(empty_left, empty_right)
    assert_equal(empty.dims(), [0])
    assert_equal(len(empty.float_values), 0)

    var owned = Expr["numpy_heaviside"].dyad(left, right)
    owned.float_values[0] = bitcast[DType.float64](UInt64(0xdeadbeef))
    assert_equal(bitcast[DType.uint64](left.float_values[0]), one)
    assert_equal(bitcast[DType.uint64](right.float_values[0]), half)

    with assert_raises(contains="numpy broadcast shape mismatch"):
        _ = Expr["numpy_heaviside"].dyad(
            noun(List[UInt64]([one, one, half]), List[Int]([3])),
            noun(List[UInt64]([one, half]), List[Int]([2])),
        )
    with assert_raises(contains="numpy_heaviside requires two arguments"):
        _ = Expr["numpy_heaviside"].monad(noun(List[UInt64]([one]), List[Int]()))
    with assert_raises(contains="Float64"):
        _ = Expr["numpy_heaviside"].dyad(Noun(List[Int]([1, 2])), noun(List[UInt64]([one]), List[Int]()))
    comptime assert Expr["numpy_heaviside axis 0"].ast.error != ""