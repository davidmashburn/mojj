"""NumPy-compatible Float64 fmod with trailing-axis broadcasting."""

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
    comptime one = UInt64(0x3ff0000000000000)
    comptime neg_one = UInt64(0xbff0000000000000)
    comptime two = UInt64(0x4000000000000000)
    comptime two_result = UInt64(0x4000000000000000)
    comptime neg_two = UInt64(0xc000000000000000)
    comptime three = UInt64(0x4008000000000000)
    comptime four = UInt64(0x4010000000000000)
    comptime neg_four = UInt64(0xc010000000000000)
    comptime five = UInt64(0x4014000000000000)
    comptime neg_five = UInt64(0xc014000000000000)

    assert_equal(Expr["numpy.fmod"].describe(), "numpy.fmod")

    for pair in List[Tuple[UInt64, UInt64, UInt64]]([
        (five, three, two_result),
        (neg_five, three, neg_two),
        (neg_five, UInt64(0xc008000000000000), neg_two),
        (five, UInt64(0xc008000000000000), two_result),
        (four, two, pos_zero),
        (neg_four, two, neg_zero),
        (four, UInt64(0xc000000000000000), pos_zero),
        (two, UInt64(0xc000000000000000), pos_zero),
        (pos_zero, one, pos_zero),
        (neg_zero, one, neg_zero),
        (neg_zero, neg_one, neg_zero),
        (one, pos_inf, one),
        (neg_one, pos_inf, neg_one),
        (pos_inf, one, quiet_nan),
        (one, pos_zero, quiet_nan),
        (one, neg_zero, quiet_nan),
    ]):
        var actual = Expr["numpy.fmod"].dyad(
            noun(List[UInt64]([pair[0]]), List[Int]()),
            noun(List[UInt64]([pair[1]]), List[Int]()),
        )
        if pair[2] == quiet_nan:
            assert_true(actual.is_scalar())
            assert_equal(bitcast[DType.uint64](actual.float_value) & quiet_nan, quiet_nan)
        else:
            check_bits(actual, pair[2])

    check_bits(
        Expr["numpy.fmod"].dyad(noun(List[UInt64]([payload_nan]), List[Int]()), noun(List[UInt64]([one]), List[Int]())),
        payload_nan,
    )
    check_bits(
        Expr["numpy.fmod"].dyad(noun(List[UInt64]([one]), List[Int]()), noun(List[UInt64]([payload_nan]), List[Int]())),
        payload_nan,
    )

    var left = noun(List[UInt64]([five, neg_five]), List[Int]([2, 1]))
    var right = noun(List[UInt64]([three, UInt64(0xc008000000000000)]), List[Int]([2]))
    var broadcasted = Expr["numpy.fmod"].dyad(left, right)
    assert_equal(broadcasted.dims(), [2, 2])
    check_bits(Noun(broadcasted.float_values[0]), two_result)
    check_bits(Noun(broadcasted.float_values[1]), two_result)
    check_bits(Noun(broadcasted.float_values[2]), neg_two)
    check_bits(Noun(broadcasted.float_values[3]), neg_two)

    var empty_left = noun(List[UInt64](), List[Int]([0]))
    var empty_right = noun(List[UInt64](), List[Int]([0]))
    var empty = Expr["numpy.fmod"].dyad(empty_left, empty_right)
    assert_equal(empty.dims(), [0])
    assert_equal(len(empty.float_values), 0)

    var owned = Expr["numpy.fmod"].dyad(left, right)
    owned.float_values[0] = bitcast[DType.float64](UInt64(0xdeadbeef))
    assert_equal(bitcast[DType.uint64](left.float_values[0]), five)
    assert_equal(bitcast[DType.uint64](right.float_values[0]), three)

    with assert_raises(contains="numpy broadcast shape mismatch"):
        _ = Expr["numpy.fmod"].dyad(
            noun(List[UInt64]([one, two, UInt64(0x4008000000000000)]), List[Int]([3])),
            noun(List[UInt64]([one, two]), List[Int]([2])),
        )
    with assert_raises(contains="numpy_fmod requires two arguments"):
        _ = Expr["numpy.fmod"].monad(noun(List[UInt64]([one]), List[Int]()))
    with assert_raises(contains="Float64"):
        _ = Expr["numpy.fmod"].dyad(Noun(List[Int]([1, 2])), noun(List[UInt64]([one]), List[Int]()))
    comptime assert Expr["numpy.fmod axis 0"].ast.error != ""