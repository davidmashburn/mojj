"""Exact Bool classification of Float64 bit patterns, integers, and Booleans."""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from _checks import check_bool as check
from mojj._predicate_words import PREDICATES, predicate_index
from mojj.numpy_predicates import _Predicate
from mojj._mapped_numpy_truth import _supports_truth_axis
from mojj._syntax import Kind, parse

from mojj import Expr, Noun, numpy_isfinite, numpy_isinf, numpy_isnan, numpy_isneginf, numpy_isposinf, numpy_logical_not, numpy_signbit, numpy_any, numpy_all, numpy_count_nonzero


def check_named[word: StringLiteral, typed: def(Noun) raises thin -> Noun](y: Noun) raises:
    var expected = typed(y)
    check(Expr[word].monad(y), expected)
    check(Expr[word, optimize=False].monad(y), expected)
    assert_equal(Expr[word, optimize=False].describe(), String(word))
    comptime assert Expr[word + " axis 0", optimize=False].ast.error != ""
    var error = String(word).replace(".", "_") + " requires one argument"
    assert_equal(diagnostic[word, True, True](y), error)
    assert_equal(diagnostic[word, False, True](y), error)


def check_recipes(y: Noun) raises:
    # Recursive execution keeps the point-free recipes independent of lowering.
    check(numpy_isfinite(y), Expr["numpy.isinf nor numpy.isnan", optimize=False].monad(y))
    check(numpy_isneginf(y), Expr["numpy.isinf and numpy.signbit", optimize=False].monad(y))
    check(numpy_isposinf(y), Expr["numpy.isinf and (numpy.logical_not of numpy.signbit)", optimize=False].monad(y))
    check_named["numpy.isfinite", numpy_isfinite](y)
    check_named["numpy.isposinf", numpy_isposinf](y)
    check_named["numpy.isneginf", numpy_isneginf](y)


def diagnostic[word: StringLiteral, optimize: Bool, dyadic: Bool](y: Noun) -> String:
    try:
        comptime if dyadic:
            _ = Expr[word, optimize=optimize].dyad(y, y)
        else:
            _ = Expr[word, optimize=optimize].monad(y)
    except error:
        return String(error)
    return ""


def check_error[word: StringLiteral, typed: def(Noun) raises thin -> Noun](y: Noun) raises:
    var expected = String()
    try:
        _ = typed(y)
    except error:
        expected = String(error)
    assert_true(expected != "", String(word))
    assert_equal(diagnostic[word, True, False](y), expected, String(word))
    assert_equal(diagnostic[word, False, False](y), expected, String(word))


def check_errors(y: Noun) raises:
    check_error["numpy.isfinite", numpy_isfinite](y)
    check_error["numpy.isposinf", numpy_isposinf](y)
    check_error["numpy.isneginf", numpy_isneginf](y)


def check_signed(y: Noun, positive: Noun, negative: Noun) raises:
    check(numpy_isposinf(y), positive)
    check(numpy_isneginf(y), negative)
    check(Expr["numpy.isposinf"].monad(y), positive)
    check(Expr["numpy.isneginf"].monad(y), negative)
    check_recipes(y)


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
    check_recipes(ints)
    check_recipes(bools)
    check_recipes(a.with_shape([16]))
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
    var positive = Noun(List[Bool](length=16, fill=False)).with_shape([2,1,8])
    var negative = positive.copy()
    positive.bool_values[4] = True
    negative.bool_values[5] = True
    check_signed(a, positive, negative)
    # A named predicate has atom rank even when its definition is a whole-noun fork.
    # Inlining that fork into atop would reduce the entire mask to one scalar.
    check(Expr["numpy.any atop numpy.isfinite"].monad(a), numpy_isfinite(a))
    check(Expr["numpy.any atop numpy.isfinite", optimize=False].monad(a), numpy_isfinite(a))
    check(Expr["numpy.any atop (numpy.isinf nor numpy.isnan)"].monad(a), Noun(True))
    check(Expr["numpy.any atop (numpy.isinf nor numpy.isnan)", optimize=False].monad(a), Noun(True))
    for i in range(len(words)):
        assert_equal(bitcast[DType.uint64](a.float_values[i]), words[i])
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
    check_recipes(Noun(List[Float64]()))
    check_recipes(Noun(List[Int]()))
    check_recipes(Noun(List[Bool]()))
    check_recipes(Noun(List[Int]()).with_shape([2,0,3]))
    check_recipes(Noun(List[Bool]()).with_shape([2,0,3]))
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
    check_errors(empty)
    with assert_raises(contains="nonnegative"):
        _ = numpy_isfinite(empty)
    var invalid = Noun(True)
    invalid.float_values.append(2.)
    check_errors(invalid)
    with assert_raises(contains="malformed Bool noun storage"):
        _ = numpy_signbit(invalid)
    with assert_raises(contains="malformed Bool noun storage"):
        _ = numpy_logical_not(invalid)
    var invalid_int = Noun(1)
    invalid_int.bool_values.append(True)
    check_errors(invalid_int)
    a.rank = 4
    check_errors(a)
    with assert_raises(contains="malformed Float64 noun shape"):
        _ = numpy_isinf(a)
    with assert_raises(contains="malformed Float64 noun shape"):
        _ = numpy_logical_not(a)
    var rank65 = Noun(-1).with_shape(List[Int](length=65, fill=1))
    check_errors(rank65)
    with assert_raises(contains="at most 64 dimensions"):
        _ = numpy_signbit(rank65)
    var oversized = Noun(List[Float64]()).with_shape([0, Int.MAX // 8 + 1])
    check_errors(oversized)
    with assert_raises(contains="shape byte count overflows"):
        _ = numpy_isnan(oversized)
    with assert_raises(contains="shape byte count overflows"):
        _ = numpy_logical_not(oversized)
