"""NumPy-compatible Float64 nextafter with trailing-axis broadcasting."""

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
    comptime pos_inf = UInt64(0x7ff0000000000000)
    comptime neg_inf = UInt64(0xfff0000000000000)
    comptime one = UInt64(0x3ff0000000000000)
    comptime neg_one = UInt64(0xbff0000000000000)
    comptime two = UInt64(0x4000000000000000)
    comptime largest_finite = UInt64(0x7fefffffffffffff)
    comptime most_negative_finite = UInt64(0xffefffffffffffff)
    comptime one_toward_two = UInt64(0x3ff0000000000001)
    comptime one_toward_zero = UInt64(0x3fefffffffffffff)
    comptime pos_subnormal = UInt64(0x1)
    comptime neg_subnormal = UInt64(0x8000000000000001)

    assert_equal(Expr["numpy_nextafter"].describe(), "numpy_nextafter")

    for bit in List[UInt64]([pos_zero, neg_zero, pos_inf, neg_inf, payload_nan]):
        check_bits(
            Expr["numpy_nextafter"].dyad(
                noun(List[UInt64]([bit]), List[Int]()),
                noun(List[UInt64]([bit]), List[Int]()),
            ),
            bit,
        )

    for pair in List[Tuple[UInt64, UInt64, UInt64]]([
        (pos_zero, neg_zero, neg_zero),
        (neg_zero, pos_zero, pos_zero),
        (pos_zero, one, pos_subnormal),
        (neg_zero, neg_one, neg_subnormal),
        (one, two, one_toward_two),
        (one, pos_zero, one_toward_zero),
        (pos_inf, pos_zero, largest_finite),
        (neg_inf, pos_zero, most_negative_finite),
        (largest_finite, pos_inf, pos_inf),
    ]):
        check_bits(
            Expr["numpy_nextafter"].dyad(
                noun(List[UInt64]([pair[0]]), List[Int]()),
                noun(List[UInt64]([pair[1]]), List[Int]()),
            ),
            pair[2],
        )

    check_bits(
        Expr["numpy_nextafter"].dyad(noun(List[UInt64]([payload_nan]), List[Int]()), noun(List[UInt64]([one]), List[Int]())),
        payload_nan,
    )
    check_bits(
        Expr["numpy_nextafter"].dyad(noun(List[UInt64]([one]), List[Int]()), noun(List[UInt64]([payload_nan]), List[Int]())),
        payload_nan,
    )

    var left = noun(List[UInt64]([one, neg_one]), List[Int]([2, 1]))
    var right = noun(List[UInt64]([two, pos_zero]), List[Int]([2]))
    var broadcasted = Expr["numpy_nextafter"].dyad(left, right)
    assert_equal(broadcasted.dims(), [2, 2])
    check_bits(Noun(broadcasted.float_values[0]), one_toward_two)
    check_bits(Noun(broadcasted.float_values[1]), one_toward_zero)
    check_bits(Noun(broadcasted.float_values[2]), UInt64(0xbfefffffffffffff))
    check_bits(Noun(broadcasted.float_values[3]), UInt64(0xbfefffffffffffff))

    var empty_left = noun(List[UInt64](), List[Int]([0]))
    var empty_right = noun(List[UInt64](), List[Int]([0]))
    var empty = Expr["numpy_nextafter"].dyad(empty_left, empty_right)
    assert_equal(empty.dims(), [0])
    assert_equal(len(empty.float_values), 0)

    var owned = Expr["numpy_nextafter"].dyad(left, right)
    owned.float_values[0] = bitcast[DType.float64](UInt64(0xdeadbeef))
    assert_equal(bitcast[DType.uint64](left.float_values[0]), one)
    assert_equal(bitcast[DType.uint64](right.float_values[0]), two)

    with assert_raises(contains="numpy broadcast shape mismatch"):
        _ = Expr["numpy_nextafter"].dyad(
            noun(List[UInt64]([one, two, UInt64(0x4008000000000000)]), List[Int]([3])),
            noun(List[UInt64]([one, two]), List[Int]([2])),
        )
    with assert_raises(contains="numpy_nextafter requires two arguments"):
        _ = Expr["numpy_nextafter"].monad(noun(List[UInt64]([one]), List[Int]()))
    with assert_raises(contains="Float64"):
        _ = Expr["numpy_nextafter"].dyad(Noun(List[Int]([1, 2])), noun(List[UInt64]([one]), List[Int]()))
    comptime assert Expr["numpy_nextafter axis 0"].ast.error != ""