"""Weighted and unweighted average shape, normalization, and storage contracts."""

from std.math import inf, isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true
from mojj.nouns import Noun
from mojj import Expr, numpy_average


def _same(x: Noun, y: Noun) raises:
    assert_equal(x.dims(), y.dims())
    assert_true(x.dtype == y.dtype)
    if x.is_scalar():
        assert_equal(
            bitcast[DType.uint64](x.float_value), bitcast[DType.uint64](y.float_value)
        )
        return
    assert_equal(len(x.float_values), len(y.float_values))
    for i in range(len(x.float_values)):
        assert_equal(
            bitcast[DType.uint64](x.float_values[i]), bitcast[DType.uint64](y.float_values[i])
        )


def main() raises:
    var y = Noun(List[Float64]([1., 2., 4., 3., 4., 8.])).with_shape([2, 3])
    var weights = Noun(List[Float64]([1., 0., 1.]))
    var rows = numpy_average(y, -1, weights=weights, keepdims=True)
    assert_equal(rows.dims(), [2, 1])
    assert_equal(rows.float_values, [2.5, 5.5])
    assert_equal(numpy_average(y, -2, weights=Noun(List[Float64]([1., 3.]))).float_values, [2.5, 3.5, 7.])
    var full = Noun(List[Float64]([1., 0., 1., 1., 0., 1.])).with_shape([2, 3])
    assert_equal(numpy_average(y, weights=full).as_float(), 4.)
    assert_equal(numpy_average(y, axis=None, weights=full).as_float(), 4.)
    assert_equal(numpy_average(y, None, full).as_float(), 4.)
    assert_equal(numpy_average(y, keepdims=True).dims(), [1, 1])
    rows.float_values[0] = 42.
    assert_equal(y.float_values[0], 1.)
    assert_equal(weights.float_values[0], 1.)

    var empty = Noun(List[Float64]()).with_shape([0, 3])
    with assert_raises(contains="division by zero"):
        _ = numpy_average(empty, 1)
    assert_equal(numpy_average(empty, 1, weights=empty).dims(), [0])
    assert_equal(numpy_average(empty, 1, weights=weights, keepdims=True).dims(), [0, 1])
    with assert_raises(contains="weights sum to zero"):
        _ = numpy_average(empty, 1, weights=Noun(List[Float64]([1., -1., 0.])))
    assert_true(isnan(numpy_average(empty).as_float()))
    assert_true(isnan(numpy_average(empty, 0).float_values[0]))
    with assert_raises(contains="weights sum to zero"):
        _ = numpy_average(empty, weights=empty)
    var huge_empty = Noun(List[Float64]()).with_shape([Int.MAX // 8, 0])
    with assert_raises(contains="weights sum to zero"):
        _ = numpy_average(huge_empty, 1, weights=huge_empty)
    var malformed_extent = Noun(List[Float64]()).with_shape([0, Int.MAX])
    with assert_raises(contains="byte count"):
        _ = numpy_average(malformed_extent)
    var high = Noun(1.).with_shape(List[Int](length=65, fill=1))
    with assert_raises(contains="64 dimensions"):
        _ = numpy_average(y, weights=high)

    var negzero = Noun(-0.0)
    assert_equal(bitcast[DType.uint64](numpy_average(negzero, weights=Noun(-1.)).float_value),
                 UInt64(0x8000000000000000))
    var infinity = inf[DType.float64]()
    assert_true(isnan(numpy_average(Noun(infinity), weights=Noun(infinity)).as_float()))
    var snan = UInt64(0xfff0000000000001)
    var nonfinite = Noun(bitcast[DType.float64](snan))
    assert_true(isnan(numpy_average(nonfinite, weights=Noun(1.)).as_float()))
    assert_equal(bitcast[DType.uint64](nonfinite.float_value), snan)
    with assert_raises(contains="out of range"):
        _ = numpy_average(Noun(5.), 0, weights=Noun(1.))
    with assert_raises(contains="axis"):
        _ = numpy_average(y, weights=weights)
    with assert_raises(contains="weight shape"):
        _ = numpy_average(y, 0, weights=weights)
    with assert_raises(contains="Float64"):
        _ = numpy_average(Noun(2))
    var bad = y.copy()
    bad.int_values.append(3)
    with assert_raises(contains="malformed"):
        _ = numpy_average(y, weights=bad)

    assert_equal(Expr["numpy_average"].describe(), "numpy_average")
    assert_equal(Expr["numpy_average axis 0"].describe(), "numpy_average axis 0")
    assert_equal(Expr["numpy_average axis _1"].describe(), "numpy_average axis _1")
    _same(Expr["numpy_average"].monad(y), numpy_average(y))
    _same(Expr["numpy_average axis 0"].monad(y), numpy_average(y, 0))
    _same(Expr["numpy_average axis _1"].monad(y), numpy_average(y, -1))
    var from_phrase = Expr["numpy_average axis 0"].monad(y)
    from_phrase.float_values[0] = 42.
    assert_equal(y.float_values[0], 1.)
    with assert_raises(contains="division by zero"):
        _ = Expr["numpy_average axis 1"].monad(empty)

    _same(Expr["numpy_average"].dyad(y, full), numpy_average(y, weights=full))
    var from_dyad = Expr["numpy_average"].dyad(y, full)
    from_dyad.float_value = 42. if from_dyad.is_scalar() else from_dyad.float_values[0]
    assert_equal(y.float_values[0], 1.)
    _same(
        Expr["numpy_average axis _1"].dyad(y, weights),
        numpy_average(y, -1, weights=weights),
    )
    var axis_weights = Noun(List[Float64]([1., 3.]))
    _same(
        Expr["numpy_average axis _2"].dyad(y, axis_weights),
        numpy_average(y, -2, weights=axis_weights),
    )
    with assert_raises(contains="axis"):
        _ = Expr["numpy_average"].dyad(y, weights)
    with assert_raises(contains="weight shape"):
        _ = Expr["numpy_average axis 0"].dyad(y, weights)
    with assert_raises(contains="weights sum to zero"):
        _ = Expr["numpy_average"].dyad(empty, empty)
    with assert_raises(contains="weights sum to zero"):
        _ = Expr["numpy_average axis 1"].dyad(
            empty, Noun(List[Float64]([1., -1., 0.]))
        )

    print("owned weighted average replay passed")
