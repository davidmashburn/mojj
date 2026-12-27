"""Float64 ptp reductions: max minus min, NaN propagation, and signed-zero lanes."""

from std.collections import List
from std.math import inf
from std.memory import bitcast
from std.sys import llvm_intrinsic
from std.testing import assert_equal, assert_raises

from mojj import Expr, Noun, numpy_ptp


def bits(value: Float64) -> UInt64:
    return bitcast[DType.uint64](value)


def f(x: UInt64) -> Float64:
    return bitcast[DType.float64](x)


def check_range_laws() raises:
    # Exercise the four assumptions in trials/lean-rewrite-checks/Range.lean
    # with the operations used by the extrema kernels, comparing raw bits.
    var fractions: List[UInt64] = [
        0, 1, 0x123456789abcd, 0x7ffffffffffff,
        0x8000000000000, 0x8000000000001, 0x923456789abcd, 0xfffffffffffff,
    ]
    var infinity = inf[DType.float64]()
    for sign_and_exponent in range(4096):
        for fraction in fractions:
            var encoding = (UInt64(sign_and_exponent) << 52) | fraction
            var x = f(encoding)
            if (sign_and_exponent & 0x7ff) == 0x7ff and fraction != 0:
                var quiet = encoding | UInt64(0x8000000000000)
                assert_equal(bits(x - x), quiet)
                var q = f(quiet)
                assert_equal(bits(q - q), quiet)
                assert_equal(bits(numpy_ptp(Noun(x)).as_float()), quiet)
            else:
                assert_equal(bits(llvm_intrinsic["llvm.maximum", Float64](-infinity, x)), encoding)
                assert_equal(bits(llvm_intrinsic["llvm.minimum", Float64](infinity, x)), encoding)


def main() raises:
    check_range_laws()
    var pos_zero = f(UInt64(0))
    var neg_zero = f(UInt64(0x8000000000000000))
    assert_equal(numpy_ptp(Noun(List[Float64]([1., 3., 2.]))).as_float(), 2.)
    assert_equal(bits(numpy_ptp(Noun(List[Float64]([pos_zero, neg_zero]))).as_float()), UInt64(0))
    assert_equal(bits(numpy_ptp(Noun(List[Float64]([neg_zero]))).as_float()), UInt64(0))
    assert_equal(bits(numpy_ptp(Noun(List[Float64]([5.]))).as_float()), UInt64(0))

    var invalid = numpy_ptp(Noun(List[Float64]([inf[DType.float64]()]))).as_float()
    # Invalid arithmetic produces a quiet NaN with platform-dependent sign and payload.
    comptime quiet_nan_mask = UInt64(0x7ff8000000000000)
    assert_equal(bits(invalid) & quiet_nan_mask, quiet_nan_mask)
    assert_equal(numpy_ptp(Noun(List[Float64]([1., inf[DType.float64]()]))).as_float(), inf[DType.float64]())
    var both_infs = Noun(List[Float64]([-inf[DType.float64](), inf[DType.float64]()]))
    assert_equal(numpy_ptp(both_infs).as_float(), inf[DType.float64]())

    var snan = f(UInt64(0x7ff8000000000021))
    assert_equal(bits(numpy_ptp(Noun(snan)).as_float()), UInt64(0x7ff8000000000021))
    var payload_nan = f(UInt64(0xfff3175ced3b817f))
    assert_equal(
        bits(numpy_ptp(Noun(List[Float64]([payload_nan, 1.]))).as_float()),
        UInt64(0xfffb175ced3b817f),
    )

    var shaped = Noun(List[Float64]([1., 4., 2., 9.])).with_shape([2, 2])
    assert_equal(numpy_ptp(shaped).as_float(), 8.)
    assert_equal(numpy_ptp(shaped, 0).float_values, [1., 5.])
    assert_equal(numpy_ptp(shaped, 1).float_values, [3., 7.])
    assert_equal(numpy_ptp(shaped, -1).float_values, [3., 7.])

    var empty = Noun(List[Float64]()).with_shape([0])
    with assert_raises(contains="zero-size array"):
        _ = numpy_ptp(empty)

    var empty_axis = Noun(List[Float64](capacity=0)).with_shape([0, 2])
    assert_equal(len(numpy_ptp(empty_axis, 1).float_values), 0)
    assert_equal(numpy_ptp(empty_axis, -1, keepdims=True).dims(), [0, 1])
    with assert_raises(contains="zero-size array"):
        _ = numpy_ptp(empty_axis, 0)
    with assert_raises(contains="zero-size array"):
        _ = numpy_ptp(empty.with_shape([0, 0]), 1)
    with assert_raises(contains="axis out of range"):
        _ = numpy_ptp(empty, 1)
    with assert_raises(contains="Float64"):
        _ = numpy_ptp(Noun(List[Int]()), 1)

    assert_equal(Expr["numpy.ptp"].describe(), "numpy.ptp")
    assert_equal(Expr["numpy.ptp axis 0"].monad(shaped).float_values, numpy_ptp(shaped, 0).float_values)
    comptime assert Expr["numpy.ptp axis 0"].ast.error == ""

    with assert_raises(contains="numpy_ptp requires one argument"):
        _ = Expr["numpy.ptp"].dyad(shaped, shaped)

    var owned = numpy_ptp(shaped, 0)
    owned.float_values[0] = 99.
    assert_equal(numpy_ptp(shaped, 0).float_values[0], 1.)

    with assert_raises(contains="Float64"):
        _ = numpy_ptp(Noun(List[Int]([1, 2])))
