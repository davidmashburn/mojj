"""NumPy-compatible Float64 logaddexp with trailing-axis broadcasting."""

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
    comptime four = UInt64(0x4010000000000000)
    comptime two = UInt64(0x4000000000000000)
    comptime neg_one = UInt64(0xbff0000000000000)
    comptime log_two = UInt64(0x3fe62e42fefa39ef)
    comptime one_one = UInt64(0x3ffb17217f7d1cf8)
    comptime neg_one_neg_one = UInt64(0xbfd3a37a020b8c22)
    comptime signaling_nan = UInt64(0xfff3175ced3b817f)
    comptime quieted_signaling = UInt64(0xfffb175ced3b817f)
    comptime payload_quiet = UInt64(0x7ff8000000000021)

    assert_equal(Expr["numpy.logaddexp"].describe(), "numpy.logaddexp")

    check_bits(
        Expr["numpy.logaddexp"].dyad(
            noun(List[UInt64]([signaling_nan]), List[Int]()),
            noun(List[UInt64]([one]), List[Int]()),
        ),
        quieted_signaling,
    )
    check_bits(
        Expr["numpy.logaddexp"].dyad(
            noun(List[UInt64]([payload_quiet]), List[Int]()),
            noun(List[UInt64]([one]), List[Int]()),
        ),
        payload_quiet,
    )

    for pair in List[Tuple[UInt64, UInt64, UInt64]]([
        (pos_zero, neg_zero, log_two),
        (neg_zero, pos_zero, log_two),
        (neg_zero, neg_zero, log_two),
        (pos_zero, pos_zero, log_two),
    ]):
        check_bits(
            Expr["numpy.logaddexp"].dyad(
                noun(List[UInt64]([pair[0]]), List[Int]()),
                noun(List[UInt64]([pair[1]]), List[Int]()),
            ),
            pair[2],
        )

    check_bits(
        Expr["numpy.logaddexp"].dyad(noun(List[UInt64]([one]), List[Int]()), noun(List[UInt64]([one]), List[Int]())),
        one_one,
    )
    check_bits(
        Expr["numpy.logaddexp"].dyad(
            noun(List[UInt64]([neg_one]), List[Int]()),
            noun(List[UInt64]([neg_one]), List[Int]()),
        ),
        neg_one_neg_one,
    )
    check_bits(
        Expr["numpy.logaddexp"].dyad(noun(List[UInt64]([pos_inf]), List[Int]()), noun(List[UInt64]([pos_inf]), List[Int]())),
        pos_inf,
    )
    check_bits(
        Expr["numpy.logaddexp"].dyad(noun(List[UInt64]([neg_inf]), List[Int]()), noun(List[UInt64]([neg_inf]), List[Int]())),
        neg_inf,
    )
    check_bits(
        Expr["numpy.logaddexp"].dyad(noun(List[UInt64]([neg_inf]), List[Int]()), noun(List[UInt64]([four]), List[Int]())),
        four,
    )
    check_bits(
        Expr["numpy.logaddexp"].dyad(noun(List[UInt64]([four]), List[Int]()), noun(List[UInt64]([neg_inf]), List[Int]())),
        four,
    )
    check_bits(
        Expr["numpy.logaddexp"].dyad(noun(List[UInt64]([pos_inf]), List[Int]()), noun(List[UInt64]([two]), List[Int]())),
        pos_inf,
    )

    var left = noun(List[UInt64]([one, UInt64(0x4008000000000000)]), List[Int]([2, 1]))
    var right = noun(List[UInt64]([neg_one, UInt64(0x0)]), List[Int]([2]))
    var broadcasted = Expr["numpy.logaddexp"].dyad(left, right)
    assert_equal(broadcasted.dims(), [2, 2])
    check_bits(Noun(broadcasted.float_values[0]), UInt64(0x3ff207e5aa8603a9))
    check_bits(Noun(broadcasted.float_values[1]), UInt64(0x3ff5031eafefb049))
    check_bits(Noun(broadcasted.float_values[2]), UInt64(0x4008252bca16a76d))
    check_bits(Noun(broadcasted.float_values[3]), UInt64(0x40086381c3f0115c))

    var empty_left = noun(List[UInt64](), List[Int]([0]))
    var empty_right = noun(List[UInt64](), List[Int]([0]))
    var empty = Expr["numpy.logaddexp"].dyad(empty_left, empty_right)
    assert_equal(empty.dims(), [0])
    assert_equal(len(empty.float_values), 0)

    var owned = Expr["numpy.logaddexp"].dyad(left, right)
    owned.float_values[0] = bitcast[DType.float64](UInt64(0xdeadbeef))
    assert_equal(bitcast[DType.uint64](left.float_values[0]), one)
    assert_equal(bitcast[DType.uint64](right.float_values[0]), neg_one)

    with assert_raises(contains="numpy broadcast shape mismatch"):
        _ = Expr["numpy.logaddexp"].dyad(
            noun(List[UInt64]([one, two, UInt64(0x4008000000000000)]), List[Int]([3])),
            noun(List[UInt64]([one, two]), List[Int]([2])),
        )
    with assert_raises(contains="numpy_logaddexp requires two arguments"):
        _ = Expr["numpy.logaddexp"].monad(noun(List[UInt64]([one]), List[Int]()))
    with assert_raises(contains="Float64"):
        _ = Expr["numpy.logaddexp"].dyad(Noun(List[Int]([1, 2])), noun(List[UInt64]([one]), List[Int]()))
    comptime assert Expr["numpy.logaddexp axis 0"].ast.error != ""