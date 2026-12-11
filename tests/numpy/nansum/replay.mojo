"""Float64 nansum reductions: NaN skipping, signed-zero normalization, and axis lanes."""

from std.collections import List
from std.math import inf
from std.memory import bitcast
from std.testing import assert_equal, assert_raises

from mojj import Expr, Noun, numpy_nansum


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

    assert_equal(bits(numpy_nansum(Noun(List[Float64]([neg_zero]))).as_float()), UInt64(0))
    assert_equal(bits(numpy_nansum(Noun(List[Float64]([quiet_nan]))).as_float()), UInt64(0))
    assert_equal(bits(numpy_nansum(Noun(snan)).as_float()), UInt64(0))
    assert_equal(bits(numpy_nansum(Noun(List[Float64]([neg_zero, neg_zero]))).as_float()), UInt64(0))
    assert_equal(bits(numpy_nansum(Noun(List[Float64]([1., quiet_nan, -1.]))).as_float()), UInt64(0))
    assert_equal(numpy_nansum(Noun(List[Float64]([1.5, quiet_nan, 2.5]))).as_float(), 4.)
    assert_equal(
        numpy_nansum(Noun(List[Float64]([inf[DType.float64](), quiet_nan]))).as_float(),
        inf[DType.float64](),
    )
    assert_equal(
        numpy_nansum(Noun(List[Float64]([-inf[DType.float64](), quiet_nan, 4.]))).as_float(),
        -inf[DType.float64](),
    )
    var invalid = numpy_nansum(Noun(List[Float64]([inf[DType.float64](), -inf[DType.float64]()]))).as_float()
    # Invalid arithmetic produces a quiet NaN with platform-dependent sign and payload.
    comptime quiet_nan_mask = UInt64(0x7ff8000000000000)
    assert_equal(bits(invalid) & quiet_nan_mask, quiet_nan_mask)
    assert_equal(numpy_nansum(Noun(List[Float64]([snan2, 2.]))).as_float(), 2.)

    var shaped = Noun(List[Float64]([quiet_nan, 1., neg_zero, 2.])).with_shape([2, 2])
    assert_equal(numpy_nansum(shaped, 0).float_values, [pos_zero, 3.])
    assert_equal(numpy_nansum(shaped, 1).float_values, [1., 2.])
    assert_equal(numpy_nansum(shaped, -1).float_values, [1., 2.])

    var mixed = Noun(List[Float64]([quiet_nan, quiet_nan, 1., -2.])).with_shape([2, 2])
    assert_equal(bits(numpy_nansum(mixed, 1).float_values[0]), UInt64(0))
    assert_equal(numpy_nansum(mixed, 1).float_values[1], -1.)

    var empty = Noun(List[Float64]()).with_shape([0])
    assert_equal(bits(numpy_nansum(empty).as_float()), UInt64(0))

    var empty_axis = Noun(List[Float64](capacity=0)).with_shape([0, 2])
    assert_equal(numpy_nansum(empty_axis, 0).float_values, [pos_zero, pos_zero])

    assert_equal(Expr["numpy.nansum"].describe(), "numpy.nansum")
    assert_equal(Expr["numpy.nansum axis 0"].monad(shaped).float_values, numpy_nansum(shaped, 0).float_values)
    comptime assert Expr["numpy.nansum axis 0"].ast.error == ""

    with assert_raises(contains="numpy_nansum requires one argument"):
        _ = Expr["numpy.nansum"].dyad(shaped, shaped)

    var owned = numpy_nansum(shaped, 0)
    owned.float_values[0] = 99.
    assert_equal(bits(shaped.float_values[0]), UInt64(0x7FF8000000000000))

    with assert_raises(contains="Float64"):
        _ = numpy_nansum(Noun(List[Int]([1, 2])))