"""Exact Bool classification of Float64 bit patterns, integers, and Booleans."""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj._predicate_words import PREDICATES, predicate_index
from mojj.numpy_predicates import _Predicate
from mojj._mapped_numpy_truth import _supports_truth_axis
from mojj._syntax import Kind, parse

from mojj import Expr, Noun, numpy_isfinite, numpy_isinf, numpy_isnan, numpy_isneginf, numpy_isposinf, numpy_logical_not, numpy_signbit, numpy_any, numpy_all, numpy_count_nonzero


def check(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_bool() and actual.same_shape(expected))
    if actual.is_scalar():
        assert_equal(actual.bool_value, expected.bool_value)
    else:
        assert_equal(actual.bool_values, expected.bool_values)


def check_signed(y: Noun, positive: Noun, negative: Noun) raises:
    check(numpy_isposinf(y), positive)
    check(numpy_isneginf(y), negative)
    check(Expr["numpy.isposinf"].monad(y), positive)
    check(Expr["numpy.isneginf"].monad(y), negative)


def check_count(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_int() and actual.same_shape(expected))
    if actual.is_scalar():
        assert_equal(actual.int_value, expected.int_value)
    else:
        assert_equal(actual.int_values, expected.int_values)


def check_not(y: Noun, expected: Noun) raises:
    check(numpy_logical_not(y), expected)
    check(Expr["numpy.logical_not"].monad(y), expected)
    check(Expr["numpy.any of numpy.logical_not"].monad(y), numpy_any(expected))
    check(Expr["numpy.all of numpy.logical_not"].monad(y), numpy_all(expected))
    check_count(Expr["numpy.count_nonzero of numpy.logical_not"].monad(y), numpy_count_nonzero(expected))
    # Axis zero is a strided fallback on these matrices; -1 is contiguous.
    check(Expr["numpy.any axis 0 of numpy.logical_not"].monad(y), numpy_any(expected, 0))
    check(Expr["numpy.all axis 0 of numpy.logical_not"].monad(y), numpy_all(expected, 0))
    check_count(Expr["numpy.count_nonzero axis 0 of numpy.logical_not"].monad(y), numpy_count_nonzero(expected, 0))
    check(Expr["numpy.any axis _1 of numpy.logical_not"].monad(y), numpy_any(expected, -1))
    check(Expr["numpy.all axis _1 of numpy.logical_not"].monad(y), numpy_all(expected, -1))
    check_count(Expr["numpy.count_nonzero axis _1 of numpy.logical_not"].monad(y), numpy_count_nonzero(expected, -1))


def main() raises:
    # Classifier tags are append-only; prepared programs use these indices.
    comptime assert len(PREDICATES) == 7
    comptime assert _Predicate.POSITIVE_INFINITY == 4 and _Predicate.NEGATIVE_INFINITY == 5
    comptime assert _Predicate.LOGICAL_NOT == 6
    comptime assert _Predicate.FINITE == 0 and _Predicate.INFINITE == 1
    comptime assert _Predicate.NAN == 2 and _Predicate.SIGN == 3
    assert_equal(predicate_index("numpy_isposinf"), 4)
    assert_equal(predicate_index("numpy_isneginf"), 5)
    assert_equal(predicate_index("numpy_logical_not"), 6)
    var parsed = parse("numpy.logical_not")
    assert_equal(parsed.error, "")
    assert_true(parsed.nodes[parsed.root].kind == Kind.SCIENTIFIC_PREDICATE)
    assert_equal(Expr["numpy.logical_not"].describe(), "numpy.logical_not")
    assert_equal(Expr["numpy.count_nonzero of numpy.logical_not"].describe(), "compose_all(numpy.count_nonzero, numpy.logical_not)")
    check(Expr["numpy.logical_not 0 1"].value(), Noun(List[Bool]([True,False])))
    check(Expr["numpy.logical_not _0. 0. 2. _3. _ __"].value(), Noun(List[Bool]([True,True,False,False,False,False])))
    check(Expr["numpy.logical_not _9223372036854775808 0 9223372036854775807"].value(), Noun(List[Bool]([False,True,False])))
    var a2 = Noun(List[Float64]([-0., 2., -3., -4.])).with_shape([2, 2])
    check(Expr["numpy.signbit"].monad(a2), Noun(List[Bool]([True, False, True, True])).with_shape([2, 2]))
    check(Expr["numpy.isfinite"].monad(a2), numpy_isfinite(a2))
    check(Expr["numpy.isinf"].monad(a2), numpy_isinf(a2))
    check(Expr["numpy.isnan"].monad(a2), numpy_isnan(a2))
    check(Expr["numpy.any of numpy.isnan"].monad(a2), Noun(False))
    check(Expr["numpy.all of numpy.isfinite"].monad(a2), Noun(True))
    var count = Expr["numpy.count_nonzero of numpy.signbit"].monad(a2)
    assert_true(count.is_scalar() and count.is_int())
    assert_equal(count.int_value, 3)
    check(Expr["numpy.any atop numpy.signbit"].monad(a2), numpy_signbit(a2))
    with assert_raises(contains="require a Float64 or Int64"):
        _ = Expr["numpy.argmin of numpy.signbit"].monad(a2)
    var columns = Expr["numpy.count_nonzero axis 0 of numpy.signbit"].monad(a2)
    assert_true(columns.is_int())
    assert_equal(columns.dims(), [2])
    assert_equal(columns.int_values, [2, 1])
    var rows = Expr["numpy.all axis _1 of numpy.signbit"].monad(a2)
    check(rows, Noun(List[Bool]([False, True])))
    var empty_axes = Noun(List[Bool]()).with_shape([2,0,3])
    var empty_all = Expr["numpy.all axis 1 of numpy.isnan"].monad(empty_axes)
    check(empty_all, Noun(List[Bool](length=6, fill=True)).with_shape([2,3]))
    var empty_count = Expr["numpy.count_nonzero axis _2 of numpy.isfinite"].monad(empty_axes)
    assert_true(empty_count.is_int() and empty_count.dims() == List[Int]([2,3]))
    assert_equal(empty_count.int_values, List[Int](length=6, fill=0))
    assert_equal(Expr["numpy.any of numpy.isnan"].describe(), "compose_all(numpy.any, numpy.isnan)")
    comptime assert Expr["numpy.isfinite axis 0"].ast.error != ""
    with assert_raises(contains="numpy_isinf requires one argument"):
        _ = Expr["numpy.isinf"].dyad(a2, a2)
    with assert_raises(contains="numpy_isnan requires one argument"):
        _ = Expr["numpy.any of numpy.isnan"].dyad(a2, a2)
    with assert_raises(contains="Int overflow in square"):
        _ = Expr["numpy.any of square"].monad(Noun(List[Int]([1, Int.MAX])))
    with assert_raises(contains="axis out of range"):
        _ = Expr["numpy.all axis 2 of numpy.isfinite"].monad(a2)
    var levels = List[Float64]()
    var words: List[UInt64] = [0, 0x8000000000000000, 1, 0x8000000000000001,
                              0x7ff0000000000000, 0xfff0000000000000,
                              0x7ff8000000000021, 0xfff0000000000013,
                              0x7fefffffffffffff, 0xffefffffffffffff,
                              0x0010000000000000, 0x8010000000000000,
                              0xfff8000000000021, 0x7ff0000000000013,
                              0x3ff0000000000000, 0xbff0000000000000]
    for word in words:
        var value = bitcast[DType.float64](word)
        levels.append(value)
        check_not(Noun(value), Noun((word & 0x7fffffffffffffff) == 0))
        check_signed(Noun(value), Noun(word == 0x7ff0000000000000), Noun(word == 0xfff0000000000000))
    var a = Noun.from_owned_float64(levels^).with_shape([2, 1, 8])
    var not_mask = Noun(List[Bool](length=16, fill=False)).with_shape([2,1,8])
    not_mask.bool_values[0] = True
    not_mask.bool_values[1] = True
    check_not(a, not_mask)
    var ints = Noun(List[Int]([Int.MIN, 0, Int.MAX, -1, 0, 1])).with_shape([2,3])
    var bools = Noun(List[Bool]([True, False, True, False, False, True])).with_shape([2,3])
    check_not(ints, Noun(List[Bool]([False,True,False,False,True,False])).with_shape([2,3]))
    check_not(bools, Noun(List[Bool]([False,True,False,True,True,False])).with_shape([2,3]))
    assert_true(not _supports_truth_axis[_Predicate.LOGICAL_NOT](ints, 0))
    assert_true(not _supports_truth_axis[_Predicate.LOGICAL_NOT](bools, 0))
    assert_true(_supports_truth_axis[_Predicate.LOGICAL_NOT](ints, -1))
    assert_true(_supports_truth_axis[_Predicate.LOGICAL_NOT](bools, -1))
    assert_true(_supports_truth_axis[_Predicate.FINITE](ints, 0))
    assert_true(_supports_truth_axis[_Predicate.SIGN](bools, 0))
    assert_true(not _supports_truth_axis[_Predicate.SIGN](ints, 0))
    for value in [Int.MIN, -1, 0, 1, Int.MAX]:
        check_not(Noun(value), Noun(value == 0))
    check_not(Noun(True), Noun(False))
    check_not(Noun(False), Noun(True))
    check_not(Noun(List[Float64]()), Noun(List[Bool]()))
    check_not(Noun(List[Int]()), Noun(List[Bool]()))
    check_not(Noun(List[Bool]()), Noun(List[Bool]()))
    check_not(Noun(List[Float64]()).with_shape([2,0,3]), Noun(List[Bool]()).with_shape([2,0,3]))
    check_not(Noun(List[Int]()).with_shape([2,0,3]), Noun(List[Bool]()).with_shape([2,0,3]))
    check_not(Noun(List[Bool]()).with_shape([2,0,3]), Noun(List[Bool]()).with_shape([2,0,3]))
    # A fresh mask owns storage, and classification leaves source bits intact.
    var owned = numpy_logical_not(a)
    owned.bool_values[0] = False
    check(numpy_logical_not(a), not_mask)
    assert_equal(ints.int_values, [Int.MIN, 0, Int.MAX, -1, 0, 1])
    assert_equal(bools.bool_values, [True, False, True, False, False, True])
    with assert_raises(contains="numpy_logical_not requires one argument"):
        _ = Expr["numpy.logical_not"].dyad(a, a)
    comptime assert Expr["numpy.logical_not axis 0"].ast.error != ""
    with assert_raises(contains="axis out of range"):
        _ = Expr["numpy.all axis 3 of numpy.logical_not"].monad(a)
    check(numpy_isfinite(a), Noun(List[Bool]([True,True,True,True,False,False,False,False,True,True,True,True,False,False,True,True])).with_shape([2,1,8]))
    check(numpy_isinf(a), Noun(List[Bool]([False,False,False,False,True,True,False,False,False,False,False,False,False,False,False,False])).with_shape([2,1,8]))
    check(numpy_isnan(a), Noun(List[Bool]([False,False,False,False,False,False,True,True,False,False,False,False,True,True,False,False])).with_shape([2,1,8]))
    check(numpy_signbit(a), Noun(List[Bool]([False,True,False,True,False,True,False,True,False,True,False,True,True,False,False,True])).with_shape([2,1,8]))
    assert_equal(bitcast[DType.uint64](a.float_values[7]), UInt64(0xfff0000000000013))
    var positive = Noun(List[Bool](length=16, fill=False)).with_shape([2,1,8])
    var negative = positive.copy()
    positive.bool_values[4] = True
    negative.bool_values[5] = True
    check_signed(a, positive, negative)
    # Contiguous and non-contiguous axes exercise the shared consumer and fallback.
    check(Expr["numpy.any axis _1 of numpy.isposinf"].monad(a), Noun(List[Bool]([True,False])).with_shape([2,1]))
    check(Expr["numpy.all axis 0 of numpy.isneginf"].monad(a), Noun(List[Bool](length=8, fill=False)).with_shape([1,8]))
    assert_equal(Expr["numpy.count_nonzero of numpy.isneginf"].monad(a).int_value, 1)
    assert_equal(Expr["numpy.isposinf"].describe(), "numpy.isposinf")
    assert_equal(Expr["numpy.isneginf"].describe(), "numpy.isneginf")
    for value in List[Int]([Int.MIN, -1, 0, 1, Int.MAX]):
        check_signed(Noun(value), Noun(False), Noun(False))
    check_signed(Noun(List[Int]([Int.MIN, 0, Int.MAX])), Noun(List[Bool]([False,False,False])), Noun(List[Bool]([False,False,False])))
    check_signed(Noun(True), Noun(False), Noun(False))
    check_signed(Noun(False), Noun(False), Noun(False))
    check_signed(Noun(List[Bool]([True,False])), Noun(List[Bool]([False,False])), Noun(List[Bool]([False,False])))
    var empty_signed = Noun(List[Float64]()).with_shape([2,0,3])
    var empty_mask = Noun(List[Bool]()).with_shape([2,0,3])
    check_signed(empty_signed, empty_mask, empty_mask)
    with assert_raises(contains="numpy_isposinf requires one argument"):
        _ = Expr["numpy.isposinf"].dyad(a, a)
    comptime assert Expr["numpy.isneginf axis 0"].ast.error != ""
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
    with assert_raises(contains="malformed Bool noun storage"):
        _ = numpy_logical_not(invalid)
    a.rank = 4
    with assert_raises(contains="malformed Float64 noun shape"):
        _ = numpy_isinf(a)
    with assert_raises(contains="malformed Float64 noun shape"):
        _ = numpy_logical_not(a)
    var rank65 = Noun(-1).with_shape(List[Int](length=65, fill=1))
    with assert_raises(contains="at most 64 dimensions"):
        _ = numpy_signbit(rank65)
    var oversized = Noun(List[Float64]()).with_shape([0, Int.MAX // 8 + 1])
    with assert_raises(contains="shape byte count overflows"):
        _ = numpy_isnan(oversized)
    with assert_raises(contains="shape byte count overflows"):
        _ = numpy_logical_not(oversized)
