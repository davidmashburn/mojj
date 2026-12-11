"""Float64 nanprod reductions: NaN skipping, signed-zero lanes, and axis products."""

from std.collections import List
from std.math import inf
from std.memory import bitcast
from std.testing import assert_equal, assert_raises

from mojj import Expr, Noun, numpy_nanprod


def bits(value: Float64) -> UInt64:
    return bitcast[DType.uint64](value)


def f(x: UInt64) -> Float64:
    return bitcast[DType.float64](x)


def main() raises:
    var pos_zero = f(UInt64(0))
    var neg_zero = f(UInt64(0x8000000000000000))
    var one = f(UInt64(0x3FF0000000000000))
    var quiet_nan = f(UInt64(0x7FF8000000000000))
    var snan = f(UInt64(0x7ff8000000000021))

    assert_equal(bits(numpy_nanprod(Noun(List[Float64]([neg_zero]))).as_float()), UInt64(0x8000000000000000))
    assert_equal(bits(numpy_nanprod(Noun(List[Float64]([pos_zero]))).as_float()), UInt64(0))
    assert_equal(bits(numpy_nanprod(Noun(List[Float64]([quiet_nan]))).as_float()), UInt64(0x3FF0000000000000))
    assert_equal(bits(numpy_nanprod(Noun(snan)).as_float()), UInt64(0x3FF0000000000000))
    assert_equal(bits(numpy_nanprod(Noun(List[Float64]([neg_zero, neg_zero]))).as_float()), UInt64(0))
    assert_equal(bits(numpy_nanprod(Noun(List[Float64]([neg_zero, pos_zero]))).as_float()), UInt64(0x8000000000000000))
    assert_equal(
        bits(numpy_nanprod(Noun(List[Float64]([2., quiet_nan, 3.]))).as_float()),
        UInt64(0x4018000000000000),
    )
    assert_equal(
        numpy_nanprod(Noun(List[Float64]([inf[DType.float64](), quiet_nan]))).as_float(),
        inf[DType.float64](),
    )
    assert_equal(
        numpy_nanprod(Noun(List[Float64]([-inf[DType.float64](), quiet_nan, 2.]))).as_float(),
        -inf[DType.float64](),
    )
    var invalid = numpy_nanprod(Noun(List[Float64]([inf[DType.float64](), pos_zero]))).as_float()
    # Invalid arithmetic produces a quiet NaN with platform-dependent sign and payload.
    comptime quiet_nan_mask = UInt64(0x7ff8000000000000)
    assert_equal(bits(invalid) & quiet_nan_mask, quiet_nan_mask)

    var shaped = Noun(List[Float64]([quiet_nan, 2., neg_zero, 3.])).with_shape([2, 2])
    assert_equal(bits(numpy_nanprod(shaped).as_float()), UInt64(0x8000000000000000))
    assert_equal(bits(numpy_nanprod(shaped, 0).float_values[0]), UInt64(0x8000000000000000))
    assert_equal(numpy_nanprod(shaped, 0).float_values[1], 6.)
    assert_equal(numpy_nanprod(shaped, 1).float_values, [2., neg_zero])
    assert_equal(numpy_nanprod(shaped, -1).float_values, [2., neg_zero])

    var mixed = Noun(List[Float64]([quiet_nan, quiet_nan, 1., -2.])).with_shape([2, 2])
    assert_equal(numpy_nanprod(mixed, 1).float_values, [one, -2.])

    var empty = Noun(List[Float64]()).with_shape([0])
    assert_equal(bits(numpy_nanprod(empty).as_float()), UInt64(0x3FF0000000000000))

    var empty_axis = Noun(List[Float64](capacity=0)).with_shape([0, 2])
    assert_equal(numpy_nanprod(empty_axis, 0).float_values, [one, one])

    assert_equal(Expr["numpy.nanprod"].describe(), "numpy.nanprod")
    assert_equal(Expr["numpy.nanprod axis 0"].monad(shaped).float_values, numpy_nanprod(shaped, 0).float_values)
    comptime assert Expr["numpy.nanprod axis 0"].ast.error == ""

    with assert_raises(contains="numpy_nanprod requires one argument"):
        _ = Expr["numpy.nanprod"].dyad(shaped, shaped)

    var owned = numpy_nanprod(shaped, 0)
    owned.float_values[0] = 99.
    assert_equal(bits(shaped.float_values[0]), UInt64(0x7FF8000000000000))

    with assert_raises(contains="Float64"):
        _ = numpy_nanprod(Noun(List[Int]([1, 2])))