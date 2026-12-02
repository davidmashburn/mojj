"""Exact Bool classification of Float64 bit patterns, integers, and Booleans."""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Noun, numpy_isfinite, numpy_isinf, numpy_isnan, numpy_signbit


def check(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_bool() and actual.same_shape(expected))
    if actual.is_scalar():
        assert_equal(actual.bool_value, expected.bool_value)
    else:
        assert_equal(actual.bool_values, expected.bool_values)


def main() raises:
    var levels = List[Float64]()
    var words: List[UInt64] = [0, 0x8000000000000000, 1, 0x8000000000000001,
                              0x7ff0000000000000, 0xfff0000000000000,
                              0x7ff8000000000021, 0xfff0000000000013]
    for word in words:
        levels.append(bitcast[DType.float64](word))
    var a = Noun.from_owned_float64(levels^).with_shape([2, 1, 4])
    check(numpy_isfinite(a), Noun(List[Bool]([True,True,True,True,False,False,False,False])).with_shape([2,1,4]))
    check(numpy_isinf(a), Noun(List[Bool]([False,False,False,False,True,True,False,False])).with_shape([2,1,4]))
    check(numpy_isnan(a), Noun(List[Bool]([False,False,False,False,False,False,True,True])).with_shape([2,1,4]))
    check(numpy_signbit(a), Noun(List[Bool]([False,True,False,True,False,True,False,True])).with_shape([2,1,4]))
    assert_equal(bitcast[DType.uint64](a.float_values[7]), UInt64(0xfff0000000000013))
    check(numpy_signbit(Noun(-0.)), Noun(True))
    check(numpy_signbit(Noun(List[Int]([Int.MIN, 0, Int.MAX]))), Noun(List[Bool]([True, False, False])))
    check(numpy_signbit(Noun(True)), Noun(False))
    check(numpy_isfinite(Noun(False)), Noun(True))
    check(numpy_isinf(Noun(Int.MIN)), Noun(False))
    check(numpy_isnan(Noun(Int.MAX)), Noun(False))
    var empty = Noun(List[Bool]()).with_shape([3, 0, 4])
    check(numpy_isnan(empty), empty)
    empty._dimensions[0] = -1
    with assert_raises(contains="nonnegative"):
        _ = numpy_isfinite(empty)
    var invalid = Noun(True)
    invalid.float_values.append(2.)
    with assert_raises(contains="malformed Bool noun storage"):
        _ = numpy_signbit(invalid)
    a.rank = 4
    with assert_raises(contains="malformed Float64 noun shape"):
        _ = numpy_isinf(a)
    var rank65 = Noun(-1).with_shape(List[Int](length=65, fill=1))
    with assert_raises(contains="at most 64 dimensions"):
        _ = numpy_signbit(rank65)
    var oversized = Noun(List[Float64]()).with_shape([0, Int.MAX // 8 + 1])
    with assert_raises(contains="shape byte count overflows"):
        _ = numpy_isnan(oversized)
