"""Identities, mixed-dtype truth, signed axes, and empty result byte limits."""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Noun, numpy_all, numpy_any, numpy_count_nonzero


def main() raises:
    var snan = UInt64(0xfff00000000000c7)
    var a = Noun(List[Float64]([0., -0., bitcast[DType.float64](snan), -0., 1., 0.])).with_shape([2, 3])
    assert_true(numpy_any(a).bool_value)
    assert_true(not numpy_all(a).bool_value)
    assert_equal(numpy_count_nonzero(a).int_value, 2)
    assert_equal(numpy_any(a, 0).bool_values, [False, True, True])
    assert_equal(numpy_all(a, -1).bool_values, [False, False])
    var counts = numpy_count_nonzero(a, -2, keepdims=True)
    assert_true(counts.is_int())
    assert_equal(counts.dims(), [1, 3])
    assert_equal(counts.int_values, [0, 1, 1])
    assert_equal(bitcast[DType.uint64](a.float_values[2]), snan)
    var b = Noun(List[Bool]([True, True, False])).with_shape([3, 1])
    assert_equal(numpy_any(b, -1, keepdims=True).bool_values, b.bool_values)
    assert_equal(numpy_count_nonzero(b, keepdims=True).dims(), [1, 1])
    assert_equal(numpy_count_nonzero(b, keepdims=True).int_values, [2])
    var ints = Noun(List[Int]([Int.MIN, Int.MAX, (1 << 53) + 1]))
    assert_true(numpy_all(ints).bool_value)
    assert_equal(numpy_count_nonzero(ints).int_value, 3)
    for axis in [0, -1]:
        var scalar = numpy_any(Noun(0), axis, keepdims=True)
        assert_true(scalar.is_scalar() and scalar.is_bool() and not scalar.bool_value)
        assert_equal(numpy_count_nonzero(Noun(True), axis).int_value, 1)
    for axis in [Int.MIN, 1, Int.MAX]:
        with assert_raises(contains="axis out of range"):
            _ = numpy_all(Noun(0.), axis)
    var empty = Noun(List[Int]()).with_shape([2, 0, 3])
    assert_true(not numpy_any(empty).bool_value)
    assert_true(numpy_all(empty).bool_value)
    assert_equal(numpy_count_nonzero(empty).int_value, 0)
    assert_equal(numpy_all(empty, 1).bool_values, List[Bool](length=6, fill=True))
    assert_equal(numpy_any(empty, 1).bool_values, List[Bool](length=6, fill=False))
    assert_equal(numpy_count_nonzero(empty, 1).int_values, List[Int](length=6, fill=0))
    assert_equal(numpy_all(empty, 0).dims(), [0, 3])
    var huge = Noun(List[Bool]()).with_shape([0, 1 << 60, 1])
    assert_equal(numpy_any(huge, -1).dims(), [0, 1 << 60])
    with assert_raises(contains="shape byte count overflows"):
        _ = numpy_count_nonzero(huge, -1)
    var excessive = Noun(True).with_shape(List[Int](length=65, fill=1))
    with assert_raises(contains="at most 64 dimensions"):
        _ = numpy_all(excessive)
    var malformed = Noun(True)
    malformed.int_values.append(0)
    with assert_raises(contains="malformed Bool noun storage"):
        _ = numpy_any(malformed)
    a._dimensions[1] = 4
    with assert_raises(contains="malformed Float64 noun shape"):
        _ = numpy_all(a)
