"""Float64 nanmin reductions: NaN skipping, signed-zero ties, and axis lanes."""

from std.collections import List
from std.math import inf
from std.memory import bitcast
from std.testing import assert_equal, assert_raises

from mojj import Expr, Noun, numpy_nanmin


def bits(value: Float64) -> UInt64:
    return bitcast[DType.uint64](value)


def f(x: UInt64) -> Float64:
    return bitcast[DType.float64](x)


def main() raises:
    var pos_zero = f(UInt64(0))
    var neg_zero = f(UInt64(0x8000000000000000))
    var quiet_nan = f(UInt64(0x7FF8000000000000))
    var snan = f(UInt64(0x7ff8000000000021))
    var snan2 = f(UInt64(0xFFF0000000012345))

    assert_equal(bits(numpy_nanmin(Noun(List[Float64]([pos_zero, neg_zero]))).as_float()), UInt64(0x8000000000000000))
    assert_equal(bits(numpy_nanmin(Noun(List[Float64]([neg_zero, pos_zero]))).as_float()), UInt64(0x8000000000000000))
    assert_equal(bits(numpy_nanmin(Noun(List[Float64]([pos_zero, pos_zero]))).as_float()), UInt64(0))
    assert_equal(numpy_nanmin(Noun(List[Float64]([3., quiet_nan, 1.]))).as_float(), 1.)
    assert_equal(numpy_nanmin(Noun(List[Float64]([1., snan2]))).as_float(), 1.)
    assert_equal(numpy_nanmin(Noun(List[Float64]([-inf[DType.float64](), quiet_nan]))).as_float(), -inf[DType.float64]())
    assert_equal(numpy_nanmin(Noun(List[Float64]([inf[DType.float64](), quiet_nan, 2.]))).as_float(), 2.)
    assert_equal(numpy_nanmin(Noun(List[Float64]([quiet_nan, inf[DType.float64]()]))).as_float(), inf[DType.float64]())

    var shaped = Noun(List[Float64]([quiet_nan, 1., neg_zero, pos_zero])).with_shape([2, 2])
    assert_equal(numpy_nanmin(shaped).as_float(), -0.)
    assert_equal(numpy_nanmin(shaped, 0).float_values, [neg_zero, pos_zero])
    assert_equal(numpy_nanmin(shaped, 1).float_values, [1., neg_zero])
    assert_equal(numpy_nanmin(shaped, -1).float_values, [1., neg_zero])

    var mixed = Noun(List[Float64]([quiet_nan, quiet_nan, 1., -2.])).with_shape([2, 2])
    assert_equal(bits(numpy_nanmin(mixed, 1).float_values[0]), UInt64(0x7FF8000000000000))
    assert_equal(numpy_nanmin(mixed, 1).float_values[1], -2.)

    assert_equal(bits(numpy_nanmin(Noun(snan)).as_float()), UInt64(0x7ff8000000000021))
    var signaling_nan = f(UInt64(0x7ff0000000000021))
    assert_equal(bits(numpy_nanmin(Noun(signaling_nan)).as_float()), UInt64(0x7ff0000000000021))
    assert_equal(bits(numpy_nanmin(Noun(List[Float64]([signaling_nan]))).as_float()), UInt64(0x7ff0000000000021))
    var pair = Noun(List[Float64]([
        f(UInt64(0xfff3175ced3b817f)),
        f(UInt64(0x7ff8000000004321)),
    ]))
    assert_equal(bits(numpy_nanmin(pair).as_float()), UInt64(0xfffb175ced3b817f))
    var columns = Noun(List[Float64]([pair.float_values[0], 1., pair.float_values[1], 2.])).with_shape([2, 2])
    var reduced = numpy_nanmin(columns, 0, keepdims=True)
    assert_equal(reduced.dims(), [1, 2])
    assert_equal(bits(reduced.float_values[0]), UInt64(0xfffb175ced3b817f))
    assert_equal(reduced.float_values[1], 1.)

    var empty = Noun(List[Float64]()).with_shape([0])
    with assert_raises(contains="no identity"):
        _ = numpy_nanmin(empty)
    with assert_raises(contains="axis out of range"):
        _ = numpy_nanmin(empty, 1)
    with assert_raises(contains="Float64"):
        _ = numpy_nanmin(Noun(List[Int]()), 1)
    var empty_axis = Noun(List[Float64]()).with_shape([0, 2])
    assert_equal(numpy_nanmin(empty_axis, -1, keepdims=True).dims(), [0, 1])
    with assert_raises(contains="no identity"):
        _ = numpy_nanmin(empty_axis, 0)
    with assert_raises(contains="no identity"):
        _ = numpy_nanmin(empty.with_shape([0, 0]), 1)

    assert_equal(Expr["numpy.nanmin"].describe(), "numpy.nanmin")
    assert_equal(Expr["numpy.nanmin axis 0"].monad(shaped).float_values, numpy_nanmin(shaped, 0).float_values)
    comptime assert Expr["numpy.nanmin axis 0"].ast.error == ""

    with assert_raises(contains="numpy_nanmin requires one argument"):
        _ = Expr["numpy.nanmin"].dyad(shaped, shaped)

    var owned = numpy_nanmin(shaped, 0)
    owned.float_values[0] = 99.
    assert_equal(bits(shaped.float_values[0]), UInt64(0x7FF8000000000000))

    with assert_raises(contains="Float64"):
        _ = numpy_nanmin(Noun(List[Int]([1, 2])))
