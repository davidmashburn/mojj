"""Exact Bool classification of Float64 bit patterns, integers, and Booleans."""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, numpy_isfinite, numpy_isinf, numpy_isnan, numpy_signbit


def check(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_bool() and actual.same_shape(expected))
    if actual.is_scalar():
        assert_equal(actual.bool_value, expected.bool_value)
    else:
        assert_equal(actual.bool_values, expected.bool_values)


def main() raises:
    var a2 = Noun(List[Float64]([-0., 2., -3., -4.])).with_shape([2, 2])
    check(Expr["numpy_signbit"].monad(a2), Noun(List[Bool]([True, False, True, True])).with_shape([2, 2]))
    check(Expr["numpy_isfinite"].monad(a2), numpy_isfinite(a2))
    check(Expr["numpy_isinf"].monad(a2), numpy_isinf(a2))
    check(Expr["numpy_isnan"].monad(a2), numpy_isnan(a2))
    check(Expr["numpy_any of numpy_isnan"].monad(a2), Noun(False))
    check(Expr["numpy_all of numpy_isfinite"].monad(a2), Noun(True))
    var count = Expr["numpy_count_nonzero of numpy_signbit"].monad(a2)
    assert_true(count.is_scalar() and count.is_int())
    assert_equal(count.int_value, 3)
    check(Expr["numpy_any atop numpy_signbit"].monad(a2), numpy_signbit(a2))
    with assert_raises(contains="require a Float64 or Int64"):
        _ = Expr["numpy_argmin of numpy_signbit"].monad(a2)
    var columns = Expr["numpy_count_nonzero axis 0 of numpy_signbit"].monad(a2)
    assert_true(columns.is_int())
    assert_equal(columns.dims(), [2])
    assert_equal(columns.int_values, [2, 1])
    var rows = Expr["numpy_all axis _1 of numpy_signbit"].monad(a2)
    check(rows, Noun(List[Bool]([False, True])))
    var empty_axes = Noun(List[Bool]()).with_shape([2,0,3])
    var empty_all = Expr["numpy_all axis 1 of numpy_isnan"].monad(empty_axes)
    check(empty_all, Noun(List[Bool](length=6, fill=True)).with_shape([2,3]))
    var empty_count = Expr["numpy_count_nonzero axis _2 of numpy_isfinite"].monad(empty_axes)
    assert_true(empty_count.is_int() and empty_count.dims() == List[Int]([2,3]))
    assert_equal(empty_count.int_values, List[Int](length=6, fill=0))
    assert_equal(Expr["numpy_any of numpy_isnan"].describe(), "compose_all(numpy_any, numpy_isnan)")
    comptime assert Expr["numpy_isfinite axis 0"].ast.error != ""
    with assert_raises(contains="numpy_isinf requires one argument"):
        _ = Expr["numpy_isinf"].dyad(a2, a2)
    with assert_raises(contains="numpy_isnan requires one argument"):
        _ = Expr["numpy_any of numpy_isnan"].dyad(a2, a2)
    with assert_raises(contains="Int overflow in square"):
        _ = Expr["numpy_any of square"].monad(Noun(List[Int]([1, Int.MAX])))
    with assert_raises(contains="axis out of range"):
        _ = Expr["numpy_all axis 2 of numpy_isfinite"].monad(a2)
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
