"""Uniform Simpson rules, shapes, exceptional values and extreme spacing."""

from std.collections import List
from std.math import inf, isnan, nan
from std.memory import bitcast
from std.testing import assert_almost_equal, assert_equal, assert_raises, assert_true

from mojj.nouns import Noun
from mojj import Expr, scipy_integrate_simpson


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
    var samples = Noun(List[Float64]([1., 2., 3., 4.]))
    assert_equal(scipy_integrate_simpson(samples).float_value, 7.5)
    for dx in [1e200, -1e-200, 1e-310]:
        assert_almost_equal(scipy_integrate_simpson(samples, dx=dx).float_value / dx, 7.5)
    var smallest = bitcast[DType.float64](UInt64(1))
    assert_equal(bitcast[DType.uint64](scipy_integrate_simpson(samples, dx=smallest).float_value), UInt64(8))
    var largest = bitcast[DType.float64](UInt64(0x7fefffffffffffff))
    var extreme = scipy_integrate_simpson(Noun(List[Float64]([largest, largest]))).float_value
    assert_almost_equal(extreme / largest, 1.)
    var cancelled = Noun(List[Float64]([-largest, largest / 2, 0.]))
    assert_almost_equal(scipy_integrate_simpson(cancelled).float_value / largest, 1. / 3.)
    var constant = Noun(List[Float64]([1e308, 1e308, 1e308]))
    assert_almost_equal(scipy_integrate_simpson(constant, dx=1e-308).float_value, 2.0)
    var survivor = Noun(List[Float64]([1e-300, largest, 0., -largest, 0.]))
    assert_almost_equal(scipy_integrate_simpson(survivor, dx=1e300).float_value, 1. / 3.)
    var one = Noun(List[Float64]([nan[DType.float64]()]))
    assert_equal(bitcast[DType.uint64](scipy_integrate_simpson(one, dx=-2.).float_value), UInt64(1) << 63)
    assert_true(isnan(scipy_integrate_simpson(one, dx=inf[DType.float64]()).float_value))
    var two = Noun(List[Float64]([3., 7.]))
    assert_equal(scipy_integrate_simpson(two, dx=-2.).float_value, -10.)
    var cubic = Noun(List[Float64]([0., 1., 8., 27., 64.]))
    assert_equal(scipy_integrate_simpson(cubic).float_value, 64.)
    var matrix = samples.with_shape([2, 2])
    assert_equal(scipy_integrate_simpson(matrix).float_values, [1.5, 3.5])
    assert_equal(scipy_integrate_simpson(matrix, axis=0).float_values, [2., 3.])
    assert_equal(scipy_integrate_simpson(matrix, axis=-2).float_values, [2., 3.])
    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    assert_equal(scipy_integrate_simpson(empty, axis=2).dims(), [2, 0])
    with assert_raises(contains="at least one sample"):
        _ = scipy_integrate_simpson(empty, axis=1)
    with assert_raises(contains="axis out of range"):
        _ = scipy_integrate_simpson(Noun(1.0))
    with assert_raises(contains="Float64"):
        _ = scipy_integrate_simpson(Noun(List[Int]([1, 2])))
    with assert_raises(contains="at least one sample"):
        _ = scipy_integrate_simpson(Noun(List[Float64]()))

    assert_equal(Expr["scipy_integrate_simpson"].describe(), "scipy_integrate_simpson")
    assert_equal(
        Expr["scipy_integrate_simpson axis 0"].describe(), "scipy_integrate_simpson axis 0"
    )
    assert_equal(
        Expr["scipy_integrate_simpson axis _1"].describe(),
        "scipy_integrate_simpson axis _1",
    )
    _same(Expr["scipy_integrate_simpson"].monad(samples), scipy_integrate_simpson(samples))
    _same(Expr["scipy_integrate_simpson"].monad(matrix), scipy_integrate_simpson(matrix))
    _same(
        Expr["scipy_integrate_simpson axis _1"].monad(matrix),
        scipy_integrate_simpson(matrix, axis=-1),
    )
    _same(
        Expr["scipy_integrate_simpson axis 0"].monad(matrix),
        scipy_integrate_simpson(matrix, axis=0),
    )
    _same(
        Expr["scipy_integrate_simpson axis _2"].monad(matrix),
        scipy_integrate_simpson(matrix, axis=-2),
    )
    var from_phrase = Expr["scipy_integrate_simpson axis 0"].monad(matrix)
    from_phrase.float_values[0] = 42.
    assert_equal(matrix.float_values, [1., 2., 3., 4.])
    assert_equal(Expr["scipy_integrate_simpson axis 2"].monad(empty).dims(), [2, 0])
    with assert_raises(contains="at least one sample"):
        _ = Expr["scipy_integrate_simpson axis 1"].monad(empty)
    with assert_raises(contains="requires one argument"):
        _ = Expr["scipy_integrate_simpson"].dyad(matrix, matrix)

    print("PASS sampled uniform Simpson")
