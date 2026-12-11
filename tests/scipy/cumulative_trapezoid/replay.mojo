"""Check signed axes, zero prefixes, coordinate order, malformed shapes and ordered panel rounding."""

from std.math import inf, isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj.nouns import Noun
from mojj.scientific import cumulative_trapezoid
from mojj import Expr, scipy_integrate_cumulative_trapezoid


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
    var samples = List[Float64]([1., 5., -2., 4.])
    var coordinates = List[Float64]([3., 5., 5., 1.])
    var y = Noun(samples)
    var x = Noun(coordinates)
    assert_equal(scipy_integrate_cumulative_trapezoid(y).float_values, cumulative_trapezoid(samples))
    assert_equal(scipy_integrate_cumulative_trapezoid(y, x).float_values,
                 cumulative_trapezoid(samples, coordinates))
    var result = scipy_integrate_cumulative_trapezoid(y, x, initial=-0.)
    assert_equal(result.float_values, [-0., 6., 6., 2.])
    assert_equal(bitcast[DType.uint64](result.float_values[0]), UInt64(0x8000000000000000))
    result.float_values[2] = 44.
    assert_equal(y.float_values, samples)
    assert_equal(x.float_values, coordinates)

    var matrix = Noun(List[Float64]([1., -1., 5., -5., -2., 2., 4., -4.])).with_shape([4, 2])
    result = scipy_integrate_cumulative_trapezoid(matrix, x, axis=-2)
    assert_equal(result.dims(), [3, 2])
    assert_equal(result.float_values, [6., -6., 6., -6., 2., -2.])
    assert_equal(scipy_integrate_cumulative_trapezoid(matrix, axis=1).float_values, [0., 0., 0., 0.])
    var one = Noun(List[Float64]([13.])).with_shape([1, 1])
    assert_equal(scipy_integrate_cumulative_trapezoid(one, axis=0).dims(), [0, 1])
    assert_equal(scipy_integrate_cumulative_trapezoid(one, x=Noun(List[Float64]([14.])),
                                                       initial=0.).float_values, [0.])
    var no_coordinates = Noun(List[Float64]())
    assert_equal(scipy_integrate_cumulative_trapezoid(one, no_coordinates, axis=-2).dims(), [0, 1])
    var one_initial = scipy_integrate_cumulative_trapezoid(one, no_coordinates, axis=1, initial=-0.)
    assert_equal(bitcast[DType.uint64](one_initial.float_values[0]), UInt64(0x8000000000000000))
    var empty = Noun(List[Float64]()).with_shape([0, 1 << 30, 1 << 22])
    assert_equal(scipy_integrate_cumulative_trapezoid(empty, axis=1).dims(), [0, (1 << 30)-1, 1 << 22])
    with assert_raises(contains="at least one"):
        _ = scipy_integrate_cumulative_trapezoid(empty, axis=0, initial=0.)
    with assert_raises(contains="one coordinate"):
        _ = scipy_integrate_cumulative_trapezoid(empty, x, axis=1)
    with assert_raises(contains="one-dimensional"):
        _ = scipy_integrate_cumulative_trapezoid(y, matrix)
    with assert_raises(contains="one coordinate"):
        _ = scipy_integrate_cumulative_trapezoid(y, Noun(List[Float64]()))
    with assert_raises(contains="zero or None"):
        _ = scipy_integrate_cumulative_trapezoid(empty, axis=1, initial=1.)
    with assert_raises(contains="axis out of range"):
        _ = scipy_integrate_cumulative_trapezoid(Noun(1.))
    with assert_raises(contains="axis out of range"):
        _ = scipy_integrate_cumulative_trapezoid(y, axis=Int.MIN)
    with assert_raises(contains="Float64"):
        _ = scipy_integrate_cumulative_trapezoid(Noun(List[Int]([1, 2])))
    with assert_raises(contains="Float64"):
        _ = scipy_integrate_cumulative_trapezoid(y, Noun(List[Int]([1, 2, 3, 4])))
    var malformed = matrix.copy()
    malformed._dimensions[0] = 0
    with assert_raises(contains="malformed"):
        _ = scipy_integrate_cumulative_trapezoid(malformed)
    var high = Noun(List[Float64]([1.])).with_shape(List[Int](length=64, fill=1))
    assert_equal(scipy_integrate_cumulative_trapezoid(high, axis=-64, initial=0.).dims(), high.dims())
    var too_high = Noun(List[Float64]([1.])).with_shape(List[Int](length=65, fill=1))
    with assert_raises(contains="64 dimensions"):
        _ = scipy_integrate_cumulative_trapezoid(too_high)
    var too_large = Noun(List[Float64]()).with_shape([0, Int.MAX // 8 + 1])
    with assert_raises(contains="byte count"):
        _ = scipy_integrate_cumulative_trapezoid(too_large)

    var neg_zero = UInt64(0x8000000000000000)
    var signed = Noun(List[Float64]([0., -0., -0.]))
    var prefix = scipy_integrate_cumulative_trapezoid(signed, dx=-1.)
    assert_equal(bitcast[DType.uint64](prefix.float_values[0]), neg_zero)
    assert_equal(bitcast[DType.uint64](prefix.float_values[1]), UInt64(0))
    var huge = bitcast[DType.float64](UInt64(0x7fefffffffffffff))
    var pair = Noun(List[Float64]([huge, huge]))
    assert_equal(scipy_integrate_cumulative_trapezoid(pair).float_values[0], inf[DType.float64]())
    assert_true(isnan(scipy_integrate_cumulative_trapezoid(pair, dx=0.).float_values[0]))
    var quarter = Noun(List[Float64]([.25, .25]))
    assert_equal(scipy_integrate_cumulative_trapezoid(quarter, Noun(List[Float64]([-huge, huge]))).float_values[0],
                 inf[DType.float64]())
    var cancellation = Noun(List[Float64]([Float64(2**54), 0., 2., 0.]))
    var backward = Noun(List[Float64]([0., 1., 2., 2. - Float64(2**53)]))
    assert_equal(scipy_integrate_cumulative_trapezoid(cancellation, backward).float_values,
                 [Float64(2**53), Float64(2**53), 0.])

    assert_equal(scipy_integrate_cumulative_trapezoid(y).float_values, [3., 4.5, 5.5])
    var panel = Noun(List[Float64]([1., -1., 5., -5., -2., 2., 4., -4.])).with_shape([4, 2])
    assert_equal(scipy_integrate_cumulative_trapezoid(panel).dims(), [4, 1])
    assert_equal(scipy_integrate_cumulative_trapezoid(panel).float_values, [0., 0., 0., 0.])
    assert_equal(Expr["scipy.integrate.cumulative_trapezoid"].monad(panel).dims(), [4, 1])
    assert_equal(Expr["scipy.integrate.cumulative_trapezoid"].monad(panel).float_values, [0., 0., 0., 0.])
    assert_equal(
        Expr["scipy.integrate.cumulative_trapezoid axis _1"].monad(panel).dims(), [4, 1]
    )
    assert_equal(
        Expr["scipy.integrate.cumulative_trapezoid axis _1"].monad(panel).float_values,
        [0., 0., 0., 0.],
    )
    assert_equal(scipy_integrate_cumulative_trapezoid(panel, axis=0).dims(), [3, 2])
    assert_equal(
        scipy_integrate_cumulative_trapezoid(panel, axis=0).float_values,
        [3., -3., 4.5, -4.5, 5.5, -5.5],
    )
    _same(
        Expr["scipy.integrate.cumulative_trapezoid axis 0"].monad(panel),
        scipy_integrate_cumulative_trapezoid(panel, axis=0),
    )
    _same(
        Expr["scipy.integrate.cumulative_trapezoid axis _2"].monad(panel),
        scipy_integrate_cumulative_trapezoid(panel, axis=-2),
    )
    assert_equal(scipy_integrate_cumulative_trapezoid(one, axis=0).dims(), [0, 1])
    _same(Expr["scipy.integrate.cumulative_trapezoid"].monad(y), scipy_integrate_cumulative_trapezoid(y))
    assert_equal(Expr["scipy.integrate.cumulative_trapezoid"].describe(), "scipy.integrate.cumulative_trapezoid")
    assert_equal(
        Expr["scipy.integrate.cumulative_trapezoid axis 0"].describe(),
        "scipy.integrate.cumulative_trapezoid axis 0",
    )
    assert_equal(
        Expr["scipy.integrate.cumulative_trapezoid axis _1"].describe(),
        "scipy.integrate.cumulative_trapezoid axis _1",
    )
    var from_phrase = Expr["scipy.integrate.cumulative_trapezoid"].monad(y)
    from_phrase.float_values[0] = 99.
    assert_equal(y.float_values, samples)
    with assert_raises(contains="axis out of range"):
        _ = Expr["scipy.integrate.cumulative_trapezoid"].monad(Noun(1.0))
    with assert_raises(contains="at least one"):
        _ = Expr["scipy.integrate.cumulative_trapezoid"].monad(Noun(List[Float64]()))
    with assert_raises(contains="Float64"):
        _ = Expr["scipy.integrate.cumulative_trapezoid"].monad(Noun(List[Int]([1, 2])))
    with assert_raises(contains="requires one argument"):
        _ = Expr["scipy.integrate.cumulative_trapezoid"].dyad(panel, panel)

    print("cumulative trapezoid replay passed")
