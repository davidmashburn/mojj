"""Python-free checks for log-sum-exp layout, special values and small tails."""

from std.collections import List
from std.math import inf, isnan, nan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj.nouns import Noun
from mojj import Expr, scipy_special_logsumexp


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
    var pinf = inf[DType.float64]()
    var ninf = -pinf
    var qnan = nan[DType.float64]()
    for axis in [-1, 0]:
        var zero = scipy_special_logsumexp(Noun(-0.0), axis)
        assert_true(zero.is_scalar())
        assert_equal(bitcast[DType.uint64](zero.float_value), UInt64(0))
    assert_equal(scipy_special_logsumexp(Noun(1e308)).float_value, 1e308)
    for axis in [1, -2, Int.MIN, Int.MAX]:
        with assert_raises(contains="axis out of range"):
            _ = scipy_special_logsumexp(Noun(0.), axis)
    for values in [List[Float64]([pinf, qnan]), List[Float64]([qnan, pinf])]:
        assert_true(isnan(scipy_special_logsumexp(Noun(values)).float_value))
    assert_equal(scipy_special_logsumexp(Noun(List[Float64]([pinf, pinf]))).float_value, pinf)
    assert_equal(scipy_special_logsumexp(Noun(List[Float64]([ninf, ninf]))).float_value, ninf)
    var signaling = UInt64(0xfff000000000002a)
    var snan_lane = Noun(List[Float64]([pinf, bitcast[DType.float64](signaling)]))
    assert_true(isnan(scipy_special_logsumexp(snan_lane).float_value))
    assert_equal(bitcast[DType.uint64](snan_lane.float_values[1]), signaling)

    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    # SciPy 1.18.0 raises IndexError with axis=None on this multidimensional
    # empty array. Our full reduction has the same identity as every empty lane.
    var all_empty = scipy_special_logsumexp(empty)
    assert_true(all_empty.is_scalar())
    assert_equal(all_empty.float_value, ninf)
    var empty_lanes = scipy_special_logsumexp(empty, -2)
    assert_equal(empty_lanes.dims(), [2, 3])
    assert_equal(empty_lanes.float_values, List[Float64](length=6, fill=ninf))
    assert_equal(scipy_special_logsumexp(empty, -1).dims(), [2, 0])

    var tensor = Noun(List[Float64]([1., ninf, ninf, 2., ninf, 3., 4., ninf])).with_shape([2, 2, 2])
    var middle = scipy_special_logsumexp(tensor, 1)
    assert_equal(middle.dims(), [2, 2])
    assert_equal(middle.float_values, [1., 2., 4., 3.])
    var first = scipy_special_logsumexp(tensor, -3)
    assert_equal(first.dims(), [2, 2])
    assert_equal(first.float_values, [1., 3., 4., 2.])

    # 100-decimal references for a dominant maximum, combined subnormals,
    # and a long lane whose small contributions follow a large one.
    var tiny = scipy_special_logsumexp(Noun(List[Float64]([0., -37.]))).float_value
    assert_true(abs(tiny - 8.533047625744066e-17) <= 2.5e-32)
    # These exponentials sum to nearly one. The true residual is smaller
    # than one ULP of the dominant input, so an absolute bound is appropriate.
    var near = Noun(List[Float64]([-3.4424771084700354e-14, -31.]))
    assert_true(abs(scipy_special_logsumexp(near).float_value - 2.6979714620157416e-30) < 1.3e-29)
    var tails = List[Float64](length=513, fill=-746.)
    tails[0] = 0.
    var combined = scipy_special_logsumexp(Noun(tails^)).float_value
    assert_equal(bitcast[DType.uint64](combined), UInt64(108))
    var long_lane = List[Float64](length=8194, fill=-40.)
    long_lane[0] = 0.
    long_lane[1] = -1.
    var accurate = scipy_special_logsumexp(Noun(long_lane^)).float_value
    assert_true(abs(accurate - 0.3132616875182483) <= 1.2e-16)

    with assert_raises(contains="Float64"):
        _ = scipy_special_logsumexp(Noun(2))
    with assert_raises(contains="Float64"):
        _ = scipy_special_logsumexp(Noun(True))
    var broken = tensor.copy()
    _ = broken.float_values.pop()
    with assert_raises(contains="malformed Float64 noun shape"):
        _ = scipy_special_logsumexp(broken, 1)
    var huge = Noun(List[Float64]()).with_shape([Int.MAX, 0])
    with assert_raises(contains="storage byte count overflows"):
        _ = scipy_special_logsumexp(huge, 1)

    assert_equal(Expr["scipy_special_logsumexp"].describe(), "scipy_special_logsumexp")
    assert_equal(
        Expr["scipy_special_logsumexp axis 0"].describe(), "scipy_special_logsumexp axis 0"
    )
    assert_equal(
        Expr["scipy_special_logsumexp axis _1"].describe(),
        "scipy_special_logsumexp axis _1",
    )
    _same(Expr["scipy_special_logsumexp"].monad(empty), scipy_special_logsumexp(empty))
    _same(Expr["scipy_special_logsumexp"].monad(tensor), scipy_special_logsumexp(tensor))
    _same(
        Expr["scipy_special_logsumexp axis 0"].monad(tensor),
        scipy_special_logsumexp(tensor, 0),
    )
    _same(
        Expr["scipy_special_logsumexp axis _1"].monad(tensor),
        scipy_special_logsumexp(tensor, -1),
    )
    _same(
        Expr["scipy_special_logsumexp axis 0"].monad(Noun(-0.0)),
        scipy_special_logsumexp(Noun(-0.0), 0),
    )
    _same(
        Expr["scipy_special_logsumexp axis _1"].monad(Noun(-0.0)),
        scipy_special_logsumexp(Noun(-0.0), -1),
    )
    var from_phrase = Expr["scipy_special_logsumexp axis 0"].monad(tensor)
    from_phrase.float_values[0] = 42.
    assert_equal(tensor.float_values[0], 1.)
    with assert_raises(contains="requires one argument"):
        _ = Expr["scipy_special_logsumexp"].dyad(tensor, tensor)

    print("log-sum-exp replay passed")
