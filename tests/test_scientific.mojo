from std.collections import List
from std.math import inf, isinf, isnan, nan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

import mojj as jj


def check_panel_reductions() raises:
    var tiny = bitcast[DType.float64](UInt64(1))
    var y = List[Float64]([0., 2., 1.])
    # The two panels are 1 and 1.5 minimum subnormals. Round the latter to 2
    # before summing. Fusing its halving with the previous prefix gives 2.
    var ordinary = jj.cumulative_trapezoid(y, tiny)
    assert_equal(bitcast[DType.uint64](ordinary[0]), UInt64(1))
    assert_equal(bitcast[DType.uint64](ordinary[1]), UInt64(3))
    var x = List[Float64]([2. * tiny, tiny, 0.])
    var descending = jj.cumulative_trapezoid(y, x, initial=-0.)
    assert_equal(bitcast[DType.uint64](descending[0]), UInt64(0x8000000000000000))
    assert_equal(bitcast[DType.uint64](descending[1]), UInt64(0x8000000000000001))
    assert_equal(bitcast[DType.uint64](descending[2]), UInt64(0x8000000000000003))
    assert_equal(bitcast[DType.uint64](jj.trapezoid(y, tiny)), UInt64(3))
    assert_equal(bitcast[DType.uint64](jj.trapezoid(y, x)), UInt64(0x8000000000000003))

    # Pinned NumPy 2.5.5 / SciPy 1.18.0 totals at pairwise grouping boundaries.
    var counts: List[Int] = [7, 8, 9, 127, 128, 129, 8193, 24001]
    var totals: List[Float64] = [0, 4, 6, 108, 112, 120, 8176, 23990]
    for fixture in range(len(counts)):
        var count = counts[fixture]
        var samples = List[Float64](length=count + 1, fill=1.0)
        samples[0] = 2e16
        samples[count] = -2e16
        var x = List[Float64](capacity=count + 1)
        for i in range(count + 1):
            x.append(Float64(i))
        assert_equal(jj.trapezoid(samples), totals[fixture])
        assert_equal(jj.trapezoid(samples, x), totals[fixture])
        var partials = jj.cumulative_trapezoid(samples, x)
        assert_equal(partials, jj.cumulative_trapezoid(samples))
        for i in range(count - 1):
            assert_equal(partials[i], 1e16)
        assert_equal(partials[count - 1], 0.0)


def main() raises:
    var tiny: Float64 = 1e-16
    var values: List[Float64] = [-tiny, 0.0, tiny]
    var mapped = jj.materialize[jj.Map[jj.Expm1]](values)
    assert_equal(mapped, values)
    assert_equal(jj.Log1p.apply(tiny), tiny)
    assert_true(isnan(jj.Log1p.apply(-2.0)))
    assert_true(isinf(jj.Log1p.apply(-1.0)))
    assert_equal(jj.Expit.apply(0.0), 0.5)
    assert_equal(jj.Expit.apply(-1000.0), 0.0)
    assert_equal(jj.Expit.apply(1000.0), 1.0)
    assert_true(abs(jj.Expit.apply(-2.0) - 0.11920292202211755) < 1e-15)
    assert_equal(jj.Map[jj.Log1p].describe(), "map(log1p, input)")

    check_panel_reductions()
    var samples: List[Float64] = [1, 3, -2, 4]
    var differences: List[Float64] = [2, -5, 6]
    assert_equal(jj.diff(samples), differences)
    assert_equal(jj.trapezoid(samples, -2.0), -7.0)
    var areas: List[Float64] = [-4, -5, -7]
    assert_equal(jj.cumulative_trapezoid(samples, -2.0), areas)
    var empty = List[Float64]()
    assert_equal(len(jj.diff(empty)), 0)
    assert_equal(jj.trapezoid(empty), 0.0)
    var single: List[Float64] = [1.0]
    assert_equal(len(jj.cumulative_trapezoid(single)), 0)
    with assert_raises():
        _ = jj.cumulative_trapezoid(empty)

    var x: List[Float64] = [2, 5, 5, 1]
    assert_equal(jj.trapezoid(samples, x=x), 2.0)
    assert_equal(jj.cumulative_trapezoid(samples, x), List[Float64]([6., 6., 2.]))
    assert_equal(jj.cumulative_trapezoid(samples, x, initial=0.0), List[Float64]([0., 6., 6., 2.]))
    assert_equal(jj.cumulative_trapezoid(samples, -2.0, initial=0.0), List[Float64]([0., -4., -5., -7.]))
    assert_equal(jj.trapezoid(empty, empty), 0.0)
    assert_equal(jj.trapezoid(single, single), 0.0)
    assert_equal(len(jj.cumulative_trapezoid(single, single)), 0)
    assert_equal(jj.cumulative_trapezoid(single, single, initial=0.0), List[Float64]([0.]))
    with assert_raises():
        _ = jj.trapezoid(samples, single)
    with assert_raises():
        _ = jj.cumulative_trapezoid(single, samples)
    with assert_raises():
        _ = jj.cumulative_trapezoid(empty, empty, initial=0.0)
    with assert_raises():
        _ = jj.cumulative_trapezoid(samples, x, initial=1.0)

    var flat_x: List[Float64] = [0, 0]
    var nonfinite: List[Float64] = [inf[DType.float64](), 4]
    assert_true(isnan(jj.trapezoid(nonfinite, flat_x)))
    assert_true(isnan(jj.cumulative_trapezoid(nonfinite, flat_x)[0]))
    var nan_x: List[Float64] = [0, nan[DType.float64]()]
    assert_true(isnan(jj.trapezoid(nonfinite, nan_x)))
    var neg_zeros: List[Float64] = [-0.0, -0.0]
    with assert_raises():
        _ = jj.trapezoid(samples, flat_x)
    assert_equal(bitcast[DType.uint64](jj.trapezoid(neg_zeros)), UInt64(0))
    var first_partial = jj.cumulative_trapezoid(neg_zeros)
    assert_equal(bitcast[DType.uint64](first_partial[0]), UInt64(0x8000000000000000))

    var bits: List[Int] = [-1, 0, 2, 1, 0, 0, 0, 1, 5]
    var packed: List[UInt8] = [177, 128]
    assert_equal(jj.packbits(bits), packed)
    var byte: List[UInt8] = [177]
    var expanded: List[UInt8] = [1, 0, 1, 1, 0, 0, 0, 1]
    assert_equal(jj.unpackbits(byte), expanded)
    assert_equal(len(jj.packbits(List[Int]())), 0)
    assert_equal(len(jj.unpackbits(List[UInt8]())), 0)
    assert_equal(jj.binary_repr(0), "0")
    assert_equal(jj.binary_repr(-13), "-1101")
    assert_equal(jj.binary_repr(Int.MIN), "-1000000000000000000000000000000000000000000000000000000000000000")
