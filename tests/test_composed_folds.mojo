"""Composed folds preserve their recursively unoptimized source behavior."""

from std.collections import List
from std.math import inf
from std.memory import bitcast
from std.testing import assert_equal, assert_true

import mojj as jj
from test_reference_expr import compare, same


def compare_dyad[source: StringLiteral](x: jj.Noun, y: jj.Noun) raises:
    assert_equal(jj.Expr[source].describe(), jj.Expr[source, optimize=False].describe())
    same(jj.Expr[source].dyad(x, y), jj.Expr[source, optimize=False].dyad(x, y))


def diagnostic[source: StringLiteral, optimize: Bool, dyadic: Bool](
    x: jj.Noun, y: jj.Noun,
) -> String:
    try:
        comptime if dyadic:
            _ = jj.Expr[source, optimize=optimize].dyad(x, y)
        else:
            _ = jj.Expr[source, optimize=optimize].monad(y)
    except error:
        return String(error)
    return ""


def compare_error[source: StringLiteral, dyadic: Bool](x: jj.Noun, y: jj.Noun) raises:
    var expected = diagnostic[source, False, dyadic](x, y)
    assert_true(expected != "", String(source))
    assert_equal(diagnostic[source, True, dyadic](x, y), expected, String(source))


def composed_monads(y: jj.Noun) raises:
    compare["sqrt of mean of square"](y)
    compare["sqrt of mean of (times reflex)"](y)
    compare["sqrt of (mean of (times reflex))"](y)
    compare["(sqrt of mean) of (times reflex)"](y)
    compare["mean of square of (identity minus mean)"](y)
    compare["mean of (square of (identity minus mean))"](y)
    compare["sum of (plus reflex)"](y)
    compare["mean of (plus reflex)"](y)
    compare["sum of double"](y)
    compare["mean of double"](y)
    compare["sum of halve"](y)
    compare["mean of halve"](y)
    compare["sum of abs of divide"](y)
    compare["mean of divide of abs"](y)
    compare["mean of square of halve"](y)
    compare["mean of (square of halve)"](y)
    compare["(mean of square) of halve"](y)
    compare["sqrt of sum of abs of divide"](y)
    compare["sqrt of (sum of (abs of divide))"](y)
    compare["sum of abs of halve of double"](y)
    compare["mean of square of halve of (identity minus mean)"](y)
    compare["sum of square of halve of minus"](y)


def composed_dyads(x: jj.Noun, y: jj.Noun) raises:
    compare_dyad["sum of (times reflex) of minus"](x, y)
    compare_dyad["(sum of (times reflex)) of minus"](x, y)
    compare_dyad["sum of ((times reflex) of minus)"](x, y)
    compare_dyad["sum of square of halve of minus"](x, y)
    compare_dyad["sum of (square of (halve of minus))"](x, y)
    compare_dyad["sqrt of sum of abs of divide"](x, y)


def check_float_bits() raises:
    var empty = jj.Noun(List[Float64]())
    composed_monads(empty)
    composed_dyads(empty, empty)
    composed_monads(jj.Noun(List[Float64]([2., -3., 4., 1e-100])))
    var special = List[Float64]([
        0., -0., 5e-324, -5e-324, 1e16, -1e16, 1e308, -1e308,
        inf[DType.float64](), -inf[DType.float64](),
        bitcast[DType.float64](UInt64(0x7ff8000000000001)),
        bitcast[DType.float64](UInt64(0xfff8000000000042)),
        bitcast[DType.float64](UInt64(0x7ff0000000000001)),
        bitcast[DType.float64](UInt64(0xfff0000000000042)),
    ])
    for a in special:
        var singleton = jj.Noun(List[Float64]([a]))
        composed_monads(singleton)
        composed_dyads(singleton, jj.Noun(List[Float64]([-0.])))
        for b in special:
            # Both orders of mixed NaN payloads matter, including in residuals.
            var x = jj.Noun(List[Float64]([a, b, 1.]))
            var y = jj.Noun(List[Float64]([b, a, -0.]))
            composed_monads(x)
            composed_dyads(x, y)


def check_fallbacks() raises:
    composed_monads(jj.Noun(2.))
    var ints = jj.Noun(List[Int]([2, -3, 4]))
    composed_monads(ints)
    composed_dyads(ints, jj.Noun(List[Int]([-1, 2, 3])))
    var matrix = jj.Noun(List[Float64]([1., 2., 3., 4.])).with_shape([2, 2])
    composed_monads(matrix)
    composed_dyads(matrix, matrix)
    var empty_matrix = jj.Noun(List[Float64]()).with_shape([0, 2])
    compare["sqrt of mean of (times reflex)"](empty_matrix)
    compare["sum of double"](empty_matrix)
    composed_dyads(empty_matrix, empty_matrix)
    var vector = jj.Noun(List[Float64]([1., 2., 3.]))
    composed_dyads(jj.Noun(2.), vector)
    composed_dyads(vector, jj.Noun(2.))
    composed_dyads(jj.Noun(2.), jj.Noun(-3.))
    compare["(sum of double) rank 1"](matrix)
    compare["sum of (double rank 0)"](matrix)
    compare["sum atop double"](matrix)
    compare["sum of square of (halve rank 0)"](matrix)
    compare["sum atop (square of halve)"](matrix)
    compare["mean of square of halve"](jj.Noun(List[Bool]([True, False])))
    compare["sum atop (plus reflex)"](vector)


def check_errors() raises:
    var two = jj.Noun(List[Float64]([1., 2.]))
    var three = jj.Noun(List[Float64]([1., 2., 3.]))
    compare_error["sum of (times reflex) of minus", True](two, three)
    compare_error["(sum of (times reflex)) of minus", True](two, three)
    compare_error["sum of ((times reflex) of minus)", True](two, three)
    var maximum = jj.Noun(List[Int]([Int.MAX]))
    compare_error["sqrt of mean of (times reflex)", False](maximum, maximum)
    compare_error["mean of (plus reflex)", False](maximum, maximum)
    compare_error["sum of double", False](maximum, maximum)
    compare_error["mean of square of double", False](two, maximum)
    compare_error["sum of square of halve of minus", True](two, three)
    compare_error["mean of square of halve", True](two, three)
    var overflowing_total = jj.Noun(List[Int]([Int.MAX, 1]))
    compare_error["mean of square of (identity minus mean)", False](
        maximum, overflowing_total)
    compare_error["sum of (times reflex) of minus", True](
        maximum, jj.Noun(List[Int]([Int.MIN])))
    compare_error["sqrt of mean of square", True](two, three)
    compare_error["mean of (double reflex)", False](two, three)


def main() raises:
    check_float_bits()
    check_fallbacks()
    check_errors()
    print("PASS test_composed_folds: recursive reference, exact atom bits, fallbacks and errors")
