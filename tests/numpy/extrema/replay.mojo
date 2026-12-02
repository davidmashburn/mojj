"""Offline Float64 min/max regressions for empty shapes, axis traversal and IEEE ties."""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_raises
from mojj import Expr, Noun, numpy_max, numpy_min


def bits(value: Float64) -> UInt64:
    return bitcast[DType.uint64](value)


def main() raises:
    var values: List[Float64] = [2., -0., 11., 8., 0., -5.]
    var y = Noun(values).with_shape([2, 3])
    assert_equal(Expr["numpy_min"].monad(y).as_float(), -5.)
    assert_equal(Expr["numpy_max axis _1"].monad(y).float_values, [11., 8.])
    assert_equal(numpy_min(y).as_float(), -5.)
    assert_equal(numpy_max(y, keepdims=True).dims(), [1, 1])
    assert_equal(numpy_min(y, 0).float_values, [2., -0., -5.])
    assert_equal(numpy_max(y, -1, keepdims=True).float_values, [11., 8.])
    assert_equal(numpy_max(y, -1, keepdims=True).dims(), [2, 1])
    assert_equal(bits(numpy_min(y, 0).float_values[1]), bits(-0.))
    assert_equal(bits(numpy_max(y, 0).float_values[1]), bits(0.))

    var first = bitcast[DType.float64](UInt64(0xfff0000000001234))
    var second = bitcast[DType.float64](UInt64(0x7ff8000000004321))
    var singleton = Noun(List[Float64]([first]))
    assert_equal(bits(numpy_min(singleton).as_float()), bits(first))
    assert_equal(bits(numpy_max(Noun(first), -1).as_float()), bits(first))
    assert_equal(numpy_min(Noun(2.), 0, keepdims=True).dims(), List[Int]())
    var several = Noun(List[Float64]([0., first, second]))
    assert_equal(bits(numpy_min(several).as_float()), UInt64(0xfff8000000001234))
    assert_equal(bits(numpy_max(several).as_float()), UInt64(0xfff8000000001234))

    var empty = Noun(List[Float64]()).with_shape([0, 3, 0])
    assert_equal(numpy_max(empty, 1).dims(), [0, 0])
    assert_equal(numpy_min(empty, 1, keepdims=True).dims(), [0, 1, 0])
    with assert_raises(contains="no identity"):
        _ = numpy_min(empty)
    with assert_raises(contains="no identity"):
        _ = numpy_max(empty, -1)
    with assert_raises(contains="axis out of range"):
        _ = numpy_min(empty, 3)
    with assert_raises(contains="axis out of range"):
        _ = numpy_max(Noun(-0.), 1)
    with assert_raises(contains="Float64"):
        _ = numpy_max(Noun(0))
    empty.rank = 4
    with assert_raises(contains="malformed"):
        _ = numpy_min(empty, 0)
