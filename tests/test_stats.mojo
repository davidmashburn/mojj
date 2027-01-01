from std.collections import List
from std.math import inf, nan
from std.testing import assert_equal, assert_raises, assert_true
import mojj as jj
from mojj.stats import (
    PairedMoments, paired_moments, paired_batch, through_origin, quantile, IndexMatrix,
    resample_paired, resample_independent, resample_clusters,
)


def close(actual: Float64, expected: Float64, tol: Float64 = 1.0e-12) raises:
    assert_true(abs(actual - expected) <= tol * max(1.0, abs(expected)))


def test_lines() raises:
    var x: List[Float64] = [1.0, 2.0, 3.0]
    var y: List[Float64] = [3.0, 5.0, 7.0]
    var first = paired_moments(x, y)
    close(first.population_covariance(), 4.0 / 3.0)
    close(first.sample_covariance(), 2.0)
    close(first.correlation(), 1.0)
    var fit = first.fit()
    close(fit.slope, 2.0)
    close(fit.intercept, 1.0)
    for i in range(len(x)):
        close(fit.predict(x[i]), y[i])
        close(fit.residual(x[i], y[i]), 0.0)
    var control: List[Float64] = [0.6, 1.1, 1.6]
    close(through_origin(x, control), 7.6 / 14.0)
    close(paired_moments(x, control).fit().intercept, 0.1)
    close(paired_moments(x, [7.0, 5.0, 3.0]).correlation(), -1.0)
    var noisy = paired_moments(x, [3.0, 6.0, 7.0]).fit()
    close(noisy.intercept, 4.0 / 3.0)
    close(noisy.residual(1.0, 3.0), -1.0 / 3.0)
    close(noisy.residual(2.0, 6.0), 2.0 / 3.0)
    close(noisy.residual(3.0, 7.0), -1.0 / 3.0)


def test_batch() raises:
    var values: List[Float64] = [
        1.0, 2.0, 3.0, 3.0, 5.0, 7.0,
        1.0, 2.0, 3.0, 0.6, 1.1, 1.6,
    ]
    var samples = jj.Noun(values).with_shape([2, 2, 3])
    var batch = paired_batch(samples)
    assert_equal(len(batch), 2)
    # The same factored verb works one matrix at a time or at rank 2.
    comptime Slopes = jj.Expr[
        "(((head dot tail) divide (head dot head)) of ((identity minus mean) rank 1)) rank 2"
    ]
    var slopes = Slopes.monad(samples).as_floats()
    assert_equal(len(slopes), 2)
    close(slopes[0], 2.0)
    close(slopes[1], 0.5)
    for i in range(len(batch)):
        close(slopes[i], batch[i].fit().slope)
    var first = jj.Expr["head"].monad(samples)
    close(paired_moments(first).sample_covariance(), 2.0)
    with assert_raises(contains="matrix"):
        _ = paired_moments(first.with_shape([3, 2]))
    with assert_raises(contains="matrix"):
        _ = paired_moments(jj.Noun(List[Float64]()).with_shape([2, 0]))
    with assert_raises(contains="Float64"):
        _ = paired_moments(jj.Noun(List[Int]([1, 2])).with_shape([2, 1]))
    with assert_raises(contains="array"):
        _ = paired_batch(samples.with_shape([2, 3, 2]))
    samples.float_values[10] = nan[DType.float64]()
    with assert_raises(contains="finite"):
        _ = paired_batch(samples)


def test_quantile() raises:
    var v: List[Float64] = [5.0, 2.0, 1.0, 2.0]
    close(quantile(v, 0.0), 1.0)
    close(quantile(v, 0.25), 1.75)
    close(quantile(v, 0.5), 2.0)
    close(quantile(v, 0.75), 2.75)
    close(quantile(v, 1.0), 5.0)
    close(v[0], 5.0)
    close(quantile([8.0], 0.7), 8.0)
    close(quantile([-1.0e308, 1.0e308], 0.5), 0.0)
    with assert_raises(contains="at least one"):
        _ = quantile([], 0.5)
    with assert_raises(contains="finite"):
        _ = quantile([1.0, inf[DType.float64]()], 0.0)
    var invalid: List[Float64] = [-0.1, 1.1, nan[DType.float64]()]
    for probability in invalid:
        with assert_raises(contains="probability"):
            _ = quantile(v, probability)


def check_partition(state: PairedMoments) raises:
    # Exact sums for x=(0,1,2,3,5,8,10), y=(3,-2,7,1,18,13,42) before shifting.
    assert_equal(state.count, 7)
    close(state.m2_x, 580.0 / 7.0)
    close(state.m2_y, 9516.0 / 7.0)
    close(state.c_xy, 2025.0 / 7.0)
    close(state.sample_covariance(), 2025.0 / 42.0)
    close(state.population_covariance(), 2025.0 / 49.0)
    close(state.fit().slope, 2025.0 / 580.0)


def test_merge() raises:
    var shift: Float64 = 1.0e12
    var x: List[Float64] = [0.0, 1.0, 2.0, 3.0, 5.0, 8.0, 10.0]
    var y: List[Float64] = [3.0, -2.0, 7.0, 1.0, 18.0, 13.0, 42.0]
    var a = PairedMoments()
    var b = PairedMoments()
    for i in range(len(x)):
        x[i] += shift
        y[i] += shift
        if i < 2:
            a.add(x[i], y[i])
        else:
            b.add(x[i], y[i])
    var forward = PairedMoments()
    forward.merge(a)
    forward.merge(b)
    forward.merge(PairedMoments())
    check_partition(forward)
    b.merge(a)
    check_partition(b)
    check_partition(paired_moments(x, y))
    # The exact mean lies halfway between consecutive representable values.
    var big: Float64 = 1.0e16
    var adjacent = paired_moments([big, big + 2.0], [0.0, 2.0])
    close(adjacent.c_xy, 2.0)
    close(adjacent.fit().predict(big), 0.0)
    close(adjacent.fit().predict(big + 2.0), 2.0)
    # Repeatedly combine equally sized, disjoint synthetic constant chunks.
    var huge = paired_moments([1.0], [2.0])
    while huge.count <= Int.MAX // 2:
        var chunk = huge
        huge.merge(chunk)
    var before = huge
    with assert_raises(contains="overflow"):
        huge.merge(before)
    assert_equal(huge.count, before.count)


def test_failures() raises:
    with assert_raises(contains="equal lengths"):
        _ = paired_moments([1.0], [2.0, 3.0])
    with assert_raises(contains="at least one"):
        _ = paired_moments([], [])
    with assert_raises(contains="at least one"):
        _ = PairedMoments().population_covariance()
    var single = paired_moments([1.0], [2.0])
    close(single.population_covariance(), 0.0)
    with assert_raises(contains="at least two"):
        _ = single.sample_covariance()
    with assert_raises(contains="at least two"):
        _ = single.fit()
    with assert_raises(contains="finite"):
        single.add(nan[DType.float64](), 0.0)
    with assert_raises(contains="finite"):
        single.add(0.0, inf[DType.float64]())
    with assert_raises(contains="finite"):
        single.add(1.0e308, 1.0)
    assert_equal(single.count, 1)
    close(single.mean_x, 1.0)
    var flat_x = paired_moments([1.0, 1.0], [1.0, 2.0])
    var flat_y = paired_moments([1.0, 2.0], [1.0, 1.0])
    close(flat_y.fit().slope, 0.0)
    close(flat_y.fit().intercept, 1.0)
    with assert_raises(contains="varying x"):
        _ = flat_x.fit()
    with assert_raises(contains="varying rows"):
        _ = flat_x.correlation()
    with assert_raises(contains="varying rows"):
        _ = flat_y.correlation()
    with assert_raises(contains="at least two"):
        _ = through_origin([1.0], [2.0])
    with assert_raises(contains="nonzero"):
        _ = through_origin([0.0, 0.0], [1.0, 2.0])


def poem_bounce(x: List[Float64], y: List[Float64]) raises -> Float64:
    var sample = jj.Expr["laminate"].dyad(jj.Noun(x), jj.Noun(y))
    return jj.Expr["(head dot tail) divide (head dot head)"].monad(sample).as_float()


def mean_difference(x: List[Float64], y: List[Float64]) raises -> Float64:
    return jj.Expr["mean"].reduce(x) - jj.Expr["mean"].reduce(y)


def slope(x: List[Float64], y: List[Float64]) raises -> Float64:
    return paired_moments(x, y).fit().slope


def test_resampling() raises:
    var large: Float64 = 18014398509481984.0
    var reordered = resample_paired[through_origin](
        [1.0, 1.0, 1.0], [large, 1.0, -large], [[0, 1, 2], [0, 2, 1]]
    )
    close(reordered[0], 1.0 / 3.0)
    close(reordered[1], 1.0 / 3.0)
    var x: List[Float64] = [1.0, 2.0]
    var y: List[Float64] = [3.0, 4.0]
    var draws: IndexMatrix = [[0, 0], [0, 1], [1, 0], [1, 1]]
    var paired = resample_paired[poem_bounce](x, y, draws)
    var expected: List[Float64] = [3.0, 2.2, 2.2, 2.0]
    assert_equal(len(paired), len(expected))
    for i in range(len(paired)):
        close(paired[i], expected[i])
    var independent = resample_independent[mean_difference](
        x, [3.0, 4.0, 5.0], draws, [[0], [2], [0], [2]]
    )
    expected = [-2.0, -3.5, -1.5, -3.0]
    assert_equal(len(independent), len(expected))
    for i in range(len(independent)):
        close(independent[i], expected[i])
    # Cluster 0 has one event, cluster 1 has two. Repeated IDs repeat all events.
    var clustered = resample_clusters[poem_bounce](
        [1.0, 2.0, 3.0], [3.0, 4.0, 7.0], [0, 1, 3], draws
    )
    expected = [3.0, 32.0 / 14.0, 32.0 / 14.0, 29.0 / 13.0]
    assert_equal(len(clustered), len(expected))
    for i in range(len(clustered)):
        close(clustered[i], expected[i])
    with assert_raises(contains="replicate 1: line fitting requires varying x"):
        _ = resample_paired[slope](x, y, [[0, 1], [1, 1]])
    with assert_raises(contains="index out of range"):
        _ = resample_paired[slope](x, y, [[-1, 1]])
    with assert_raises(contains="index out of range"):
        _ = resample_clusters[slope](x, y, [0, 2], [[1]])
    with assert_raises(contains="increase strictly"):
        _ = resample_clusters[slope](x, y, [0, 0, 2], [[0]])
    with assert_raises(contains="span all"):
        _ = resample_clusters[slope](x, y, [0, 1], [[0]])
    with assert_raises(contains="replicate counts"):
        _ = resample_independent[slope](x, y, draws, [[0]])
    with assert_raises(contains="rectangular"):
        _ = resample_paired[slope](x, y, [[0, 1], [0]])
    with assert_raises(contains="finite"):
        _ = resample_paired[poem_bounce]([0.0], [0.0], [[0]])


def main() raises:
    test_lines()
    test_batch()
    test_quantile()
    test_merge()
    test_failures()
    test_resampling()
    print("PASS checked statistics")
