"""Three-way broadcasting, selected bits, byte limits, and malformed storage."""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Noun, numpy_where


def main() raises:
    var snan = UInt64(0xfff0000000000021)
    var signal = bitcast[DType.float64](snan)
    var c = Noun(List[Bool]([True, False, False, True])).with_shape([2, 1, 2])
    var x = Noun(List[Float64]([signal, -0., 5.])).with_shape([1, 3, 1])
    var y = Noun(List[Float64]([9., 1.]))
    var out = numpy_where(c, x, y)
    assert_true(out.is_float64())
    assert_equal(out.dims(), [2, 3, 2])
    var expected: List[Float64] = [signal,1.,-0.,1.,5.,1.,9.,signal,9.,-0.,9.,5.]
    for i in range(len(expected)):
        assert_equal(bitcast[DType.uint64](out.float_values[i]), bitcast[DType.uint64](expected[i]))
    assert_equal(bitcast[DType.uint64](numpy_where(Noun(True), Noun(signal), Noun(0.)).float_value), snan)
    var b = numpy_where(c, Noun(True), Noun(False))
    assert_true(b.is_bool() and b.same_shape(c))
    assert_equal(b.bool_values, c.bool_values)
    b.bool_values[0] = False
    assert_true(c.bool_values[0])
    var single = Noun(List[Bool]([False])).with_shape([1, 1, 1])
    var selected = numpy_where(single, Noun(False), Noun(True))
    assert_true(selected.bool_values[0])
    assert_equal(selected.dims(), [1, 1, 1])
    var empty = Noun(List[Float64]()).with_shape([3, 0, 1])
    assert_equal(numpy_where(Noun(False), empty, y).dims(), [3, 0, 2])
    var huge = Noun(List[Float64]()).with_shape([0, 1 << 59, 1])
    var four = Noun(List[Bool]([True, False, True, False]))
    with assert_raises(contains="shape byte count overflows"):
        _ = numpy_where(four, huge, Noun(0.))
    var huge_bool = Noun(List[Bool]()).with_shape([0, 1 << 59, 1])
    assert_equal(numpy_where(four, huge_bool, Noun(False)).dims(), [0, 1 << 59, 4])
    with assert_raises(contains="broadcast shape mismatch"):
        _ = numpy_where(Noun(False), empty, Noun(List[Float64]([0., 1.])).with_shape([2, 1]))
    with assert_raises(contains="requires a Bool"):
        _ = numpy_where(Noun(1), x, y)
    with assert_raises(contains="matching Float64, Int64, or Bool"):
        _ = numpy_where(Noun(True), Noun(False), y)
    with assert_raises(contains="matching Float64, Int64, or Bool"):
        _ = numpy_where(Noun(True), Noun(1), Noun(2.))
    var excessive = Noun(True).with_shape(List[Int](length=65, fill=1))
    with assert_raises(contains="at most 64 dimensions"):
        _ = numpy_where(excessive, Noun(True), Noun(False))
    var selector = Noun(List[Bool]([True, False, True, False]))
    var large_x = Noun(List[Int]([Int.MIN + 1, 0, (1 << 53) + 1, 0])).with_shape([1, 4])
    var exact = numpy_where(selector, large_x, Noun(Int.MAX))
    assert_true(exact.is_int())
    assert_equal(exact.dims(), [1, 4])
    assert_equal(exact.int_values, [Int.MIN + 1, Int.MAX, (1 << 53) + 1, Int.MAX])
    # A scalar condition still validates both choices.
    y.bool_values.append(False)
    with assert_raises(contains="malformed Float64 noun storage"):
        _ = numpy_where(Noun(True), x, y)
    c._dimensions[0] = 7
    with assert_raises(contains="malformed Bool noun shape"):
        _ = numpy_where(c, x, x)
