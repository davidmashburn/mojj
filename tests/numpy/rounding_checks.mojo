"""Shared exact checks for words that copy Bool and Int64 inputs unchanged."""

from std.collections import List
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun
from mojj.numpy_unary import UnaryRegistry


def check_copy(var result: Noun, y: Noun) raises:
    assert_true(result.dtype == y.dtype)
    assert_true(result.same_shape(y))
    if y.is_scalar():
        if y.is_int():
            assert_equal(result.int_value, y.int_value)
        else:
            assert_equal(result.bool_value, y.bool_value)
    elif y.is_int():
        assert_equal(result.int_values, y.int_values)
        if y.length():
            result.int_values[0] = 0
            assert_equal(y.int_values[0], Int.MIN)
    else:
        assert_equal(result.bool_values, y.bool_values)
        if y.length():
            result.bool_values[0] = False
            assert_true(y.bool_values[0])


def check_integral[word: StringLiteral, typed: def(Noun) raises thin -> Noun]() raises:
    var integers = Noun(List[Int]([Int.MIN, 9007199254740993, -9007199254740993, Int.MAX]))
    var flags = Noun(List[Bool]([True, False, True, True]))
    var cases: List[Noun] = [
        Noun(Int.MAX), Noun(False), Noun(True), integers.copy(), flags.copy(),
        integers.with_shape([2, 2]), flags.with_shape([2, 2]),
        Noun(List[Int]()).with_shape([2, 0, 3]), Noun(List[Bool]()).with_shape([0, 2]),
    ]
    for i in range(len(cases)):
        ref y = cases[i]
        check_copy(typed(y), y)
        check_copy(Expr[word].monad(y), y)
        check_copy(UnaryRegistry.run(UnaryRegistry.index(String(word)), y), y)

    integers.bool_values.append(True)
    with assert_raises(contains="malformed Int64 noun storage"):
        _ = typed(integers)
    flags.rank = 2
    with assert_raises(contains="malformed Bool noun shape"):
        _ = Expr[word].monad(flags)
