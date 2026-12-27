"""Composed folds preserve their recursively unoptimized source behavior."""

from std.collections import List
from std.math import inf
from std.memory import bitcast
from std.testing import assert_equal, assert_true

import mojj as jj
from mojj._mapped_numpy_sum import _single_nan_payload, _supports_mapped_numpy_sum
from mojj._pairwise_sum import _ListSource
from mojj._optimizer import _Syntax
from mojj._session import Session, evaluate
from mojj._syntax import Kind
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


def selects_numpy_sum[source: StringLiteral]() -> Bool:
    comptime ast = jj.Expr[source].ast
    return comptime(_supports_mapped_numpy_sum(ast, ast.root))


def check_replay_guard() raises:
    # PairwiseReplay.lean compares the entire quieted identity. Exercise both
    # the last lane in the vectorized scan and the scalar remainder.
    var quiet = UInt64(0x7ff8000000001111)
    var result = bitcast[DType.float64](quiet)
    for index in [7, 8]:
        var data = List[Float64](length=9, fill=1.)
        data[0] = result
        data[index] = bitcast[DType.float64](UInt64(0x7ff0000000001111))
        assert_true(_single_nan_payload(_ListSource(data), len(data), result))
        for other in [quiet + 1, quiet | (UInt64(1) << 63)]:
            data[index] = bitcast[DType.float64](other)
            assert_true(not _single_nan_payload(_ListSource(data), len(data), result))
            compare["numpy.sum of square"](jj.Noun(data))
            compare["numpy.mean of (times reflex)"](jj.Noun(data))


def selects_numpy_application[source: StringLiteral]() -> Bool:
    comptime ast = _Syntax[source, True].lowered
    comptime assert ast.error == "" and ast.nodes[ast.root].kind == Kind.MONAD
    return comptime(_supports_mapped_numpy_sum(ast, ast.nodes[ast.root].a))


def compare_numpy_application[source: StringLiteral](env: Session) raises:
    var actual = jj.Noun(0)
    var expected = jj.Noun(0)
    var message = String()
    var reference_error = String()
    try:
        actual = evaluate[source](env)
    except error:
        message = String(error)
    try:
        expected = evaluate[source, optimize=False](env)
    except error:
        reference_error = String(error)
    assert_equal(message, reference_error, String(source))
    if message == "":
        same(actual, expected)


def compare_numpy_applications(y: jj.Noun) raises:
    var env = Session()
    env.assign("x", y.copy())
    compare_numpy_application["numpy.sum square halve x"](env)
    compare_numpy_application["numpy.mean numpy.square double halve x"](env)
    compare_numpy_application["numpy.sum square x"](env)
    compare_numpy_application["numpy.mean (times reflex) x"](env)
    compare_numpy_application["numpy.sum numpy.square x"](env)
    compare_numpy_application["double numpy.sum square x"](env)


def check_numpy_squares() raises:
    assert_true(selects_numpy_sum["numpy.sum of square"]())
    assert_true(selects_numpy_sum["numpy.mean of (times reflex)"]())
    assert_true(selects_numpy_sum["numpy.sum of numpy.square"]())
    assert_true(not selects_numpy_sum["numpy.sum axis 0 of square"]())
    assert_true(not selects_numpy_sum["numpy.sum of (square rank 0)"]())
    assert_true(not selects_numpy_sum["numpy.sum of nand"]())
    assert_true(selects_numpy_application["numpy.sum square x"]())
    assert_true(selects_numpy_application["numpy.mean (times reflex) x"]())
    assert_true(selects_numpy_application["numpy.sum numpy.square x"]())
    assert_true(selects_numpy_application["numpy.sum numpy.absolute x"]())
    assert_true(selects_numpy_application["numpy.sum scipy.special.entr x"]())
    assert_true(not selects_numpy_application["numpy.sum axis 0 square x"]())
    assert_true(not selects_numpy_application["numpy.sum (square rank 0) x"]())
    assert_true(selects_numpy_application["numpy.sum square halve x"]())
    assert_true(selects_numpy_application["numpy.mean numpy.square double halve x"]())
    assert_true(selects_numpy_application["numpy.sum (numpy.absolute of halve) x"]())
    assert_true(selects_numpy_sum["sqrt of numpy.mean of square of halve"]())
    assert_true(selects_numpy_sum["(numpy.sum of square) of double"]())
    assert_true(selects_numpy_sum["numpy.mean of (scipy.special.entr of abs)"]())
    assert_true(not selects_numpy_sum["numpy.mean of double of square"]())
    assert_true(not selects_numpy_sum["numpy.mean of square of (halve rank 0)"]())
    assert_true(not selects_numpy_sum["numpy.sum axis 0 of square of halve"]())
    assert_true(not selects_numpy_sum["numpy.sum of square of nand"]())
    comptime delta = _Syntax["numpy.sum square x - y", True].lowered
    comptime assert delta.nodes[delta.root].kind == Kind.MONAD
    comptime assert delta.nodes[delta.nodes[delta.root].b].kind == Kind.DYAD
    comptime nested = _Syntax["double numpy.sum square x", True].lowered
    comptime child = nested.nodes[nested.nodes[nested.root].b]
    comptime assert _supports_mapped_numpy_sum(nested, child.a)
    # At this size NumPy adds from the left, while ordinary sum groups
    # from the right. Adding three ones together first changes the bits.
    var witness = jj.Noun(List[Float64]([134217728., 1., 1., 1.]))
    assert_equal(jj.Expr["numpy.sum of square"].monad(witness).as_float(), 18014398509481984.)
    assert_equal(jj.Expr["sum of square"].monad(witness).as_float(), 18014398509481988.)
    for n in [0, 1, 2, 7, 8, 9, 15, 16, 17, 127, 128, 129, 255, 256, 257]:
        var data = List[Float64]()
        for i in range(n):
            data.append(Float64(i - 10) / 7.)
        var y = jj.Noun(data^).with_shape([1, n])
        compare["numpy.mean of square"](y)
        compare["sqrt of numpy.mean of square of halve"](y)
        compare["(numpy.sum of square) of (plus reflex)"](y)
        compare["numpy.mean of (scipy.special.entr of abs)"](y)
        compare["numpy.sum of numpy.absolute of divide"](y)
        compare["numpy.mean of (square of halve of double)"](y)
        compare["numpy.sum of (times reflex)"](y)
        compare["numpy.mean of numpy.square"](y)
        compare["numpy.sum axis 0 of square"](y)
        compare_numpy_applications(y)
    var mixed = jj.Noun(List[Float64]([
        bitcast[DType.float64](UInt64(0x7ff8000000000001)),
        bitcast[DType.float64](UInt64(0xfff0000000000042)),
    ]))
    compare["numpy.mean of (times reflex)"](mixed)
    compare_numpy_applications(mixed)
    compare["double of numpy.mean of square of halve"](mixed)
    compare["numpy.sum of (numpy.absolute of abs)"](mixed)
    compare["numpy.mean of (scipy.special.entr of abs)"](mixed)
    var extremes = jj.Noun(List[Float64]([
        -0., 0., inf[DType.float64](), -inf[DType.float64](), 1e308, -1e308, 1e-310, -1e-310,
    ]))
    compare["numpy.mean of square of double of halve"](extremes)
    compare["numpy.sum of numpy.absolute of divide"](extremes)
    compare["numpy.sum of scipy.special.entr of halve"](extremes)
    compare_error["numpy.sum of square of double", False](
        jj.Noun(0), jj.Noun(List[Int]([Int.MAX]))
    )
    mixed.bool_values.append(True)
    compare["numpy.sum of square"](mixed)
    compare_numpy_applications(jj.Noun(2.))
    compare_numpy_applications(jj.Noun(List[Int]([2, -3, 4])))
    compare_numpy_applications(jj.Noun(List[Bool]([True, False])))
    var maximum = jj.Noun(List[Int]([Int.MAX]))
    compare_error["numpy.sum of square", False](maximum, maximum)
    compare_error["numpy.sum of (times reflex)", False](maximum, maximum)
    compare["numpy.sum of numpy.square"](maximum)
    compare_numpy_applications(maximum)
    var malformed = jj.Noun(List[Float64]([1., 2.]))
    malformed._dimensions.append(2)
    compare_numpy_applications(malformed)
    same(jj.Expr["numpy.sum square 2.0 3.0"].value(),
         jj.Expr["numpy.sum square 2.0 3.0", False].value())
    comptime bound = "(numpy.sum square 2.0 3.0) bind plus"
    same(jj.Expr[bound].monad(jj.Noun(1.)), jj.Expr[bound, False].monad(jj.Noun(1.)))
    assert_equal(jj.Expr[bound].describe(), jj.Expr[bound, False].describe())


def main() raises:
    check_float_bits()
    check_fallbacks()
    check_errors()
    check_replay_guard()
    check_numpy_squares()
    print("PASS test_composed_folds: recursive reference, exact atom bits, fallbacks and errors")
