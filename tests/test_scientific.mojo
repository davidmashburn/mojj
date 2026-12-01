from std.collections import List
from std.math import isinf, isnan
from std.testing import assert_equal, assert_raises, assert_true

import mojj as jj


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
