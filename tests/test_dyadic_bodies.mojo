"""Dyadic bodies preserve native bits, agreement, diagnostics, and valence."""

from std.collections import List
from std.math import inf
from std.memory import bitcast
from std.testing import assert_equal, assert_true

import mojj as jj
from mojj._verb_base import Verb, WHOLE_NOUN_RANK
from mojj.predicates import And, Greater, GreaterEqual, LessEqual, Nand, Nor, Or, Unequal
from mojj.strings import _Verb
from mojj.verbs import Doubled, Squared


def same_storage(actual: jj.Noun, expected: jj.Noun) raises:
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.rank, expected.rank)
    assert_equal(actual._dimensions, expected._dimensions)
    assert_equal(actual.int_value, expected.int_value)
    assert_equal(bitcast[DType.uint64](actual.float_value), bitcast[DType.uint64](expected.float_value))
    assert_equal(actual.bool_value, expected.bool_value)
    assert_equal(actual.int_values, expected.int_values)
    assert_equal(actual.bool_values, expected.bool_values)
    assert_equal(len(actual.float_values), len(expected.float_values))
    for i in range(len(actual.float_values)):
        assert_equal(bitcast[DType.uint64](actual.float_values[i]), bitcast[DType.uint64](expected.float_values[i]))


def named[word: StringLiteral](x: jj.Noun, y: jj.Noun, native: jj.Noun) raises:
    comptime Reference = _Verb[word, jj.Expr[word].ast.root, False, False]
    comptime assert Reference.dyadic_definition >= 0
    same_storage(jj.Expr[word, optimize=False].dyad(x, y), native)
    same_storage(jj.Expr[word].dyad(x, y), native)
    assert_equal(jj.Expr[word].describe(), jj.Expr[word, optimize=False].describe())


def check[word: StringLiteral, Native: Verb](x: jj.Noun, y: jj.Noun) raises:
    comptime Reference = _Verb[word, jj.Expr[word].ast.root, False, False]
    assert_equal(Reference.monad_rank(), Native.monad_rank())
    assert_equal(Reference.left_rank(), Native.left_rank())
    assert_equal(Reference.right_rank(), Native.right_rank())
    for rank in [0, 1, 3]:
        assert_equal(Reference.monad_cell_rank(rank), Native.monad_cell_rank(rank))
        assert_equal(Reference.left_cell_rank(rank), Native.left_cell_rank(rank))
        assert_equal(Reference.right_cell_rank(rank), Native.right_cell_rank(rank))
    named[word](x, y, Native.dyad(x, y))


def booleans(x: jj.Noun, y: jj.Noun) raises:
    check["and", And](x, y)
    check["or", Or](x, y)
    check["nand", Nand](x, y)
    check["nor", Nor](x, y)


def comparisons(x: jj.Noun, y: jj.Noun) raises:
    check["unequal", Unequal](x, y)
    check["less_equal", LessEqual](x, y)
    check["greater", Greater](x, y)
    check["greater_equal", GreaterEqual](x, y)


def maximum(x: jj.Noun, y: jj.Noun) raises:
    comptime Reference = _Verb["numpy.maximum", jj.Expr["numpy.maximum"].ast.root, False, False]
    assert_equal(Reference.monad_rank(), WHOLE_NOUN_RANK)
    assert_equal(Reference.left_rank(), WHOLE_NOUN_RANK)
    assert_equal(Reference.right_rank(), WHOLE_NOUN_RANK)
    for rank in [0, 1, 3]:
        assert_equal(Reference.left_cell_rank(rank), rank)
        assert_equal(Reference.right_cell_rank(rank), rank)
    named["numpy.maximum"](x, y, jj.numpy_maximum(x, y))


def diagnostic[word: StringLiteral, optimize: Bool = False, monadic: Bool = False](
    x: jj.Noun, y: jj.Noun,
) -> String:
    try:
        comptime if monadic:
            _ = jj.Expr[word, optimize=optimize].monad(y)
        else:
            _ = jj.Expr[word, optimize=optimize].dyad(x, y)
    except error:
        return String(error)
    return ""


def native_error[Native: Verb](x: jj.Noun, y: jj.Noun) -> String:
    try:
        _ = Native.dyad(x, y)
    except error:
        return String(error)
    return ""


def failure[word: StringLiteral, Native: Verb](
    x: jj.Noun, y: jj.Noun, expected: String,
) raises:
    assert_equal(native_error[Native](x, y), expected)
    assert_equal(diagnostic[word](x, y), expected)
    assert_equal(diagnostic[word, True](x, y), expected)


def maximum_failure(x: jj.Noun, y: jj.Noun, expected: String) raises:
    var native = ""
    try:
        _ = jj.numpy_maximum(x, y)
    except error:
        native = String(error)
    assert_equal(native, expected)
    assert_equal(diagnostic["numpy.maximum"](x, y), expected)
    assert_equal(diagnostic["numpy.maximum", True](x, y), expected)


def check_booleans() raises:
    for left in [False, True]:
        for right in [False, True]:
            booleans(jj.Noun(left), jj.Noun(right))
            named["and"](jj.Noun(left), jj.Noun(right), jj.Noun(left and right))
            named["or"](jj.Noun(left), jj.Noun(right), jj.Noun(left or right))
            named["nand"](jj.Noun(left), jj.Noun(right), jj.Noun(not (left and right)))
            named["nor"](jj.Noun(left), jj.Noun(right), jj.Noun(not (left or right)))
    var flags = jj.Noun(List[Bool]([False, True, True, False])).with_shape([2, 2])
    for scalar in [jj.Noun(False), jj.Noun(1), jj.Noun(-0.), jj.Noun(1.000000000000001)]:
        booleans(scalar, flags)
        booleans(flags, scalar)
    # A length-two vector agrees with the leading axis, rather than the last.
    var prefix = jj.Noun(List[Int]([0, 1]))
    booleans(prefix, flags)
    booleans(flags, prefix)

    # Each argument is close enough to one, but they differ from each other.
    var above = jj.Noun(1.0000000000000566)
    var below = jj.Noun(0.9999999999999435)
    named["unequal"](above, below, jj.Noun(True))
    named["and"](above, below, jj.Noun(True))
    named["or"](above, below, jj.Noun(True))
    booleans(above, below)
    var stale = jj.Noun(1)
    stale.bool_values.append(False)
    booleans(stale, flags)
    booleans(flags, stale)

    # Empty agreement never reads the invalid scalar's Boolean value.
    for empty in [
        jj.Noun(List[Bool]()), jj.Noun(List[Int]()),
        jj.Noun(List[Float64]()).with_shape([2, 0, 3]),
    ]:
        for invalid in [jj.Noun(Int.MIN), jj.Noun(3.), jj.Noun(inf[DType.float64]())]:
            booleans(invalid, empty)
            booleans(empty, invalid)
    var empty = jj.Noun(List[Bool]()).with_shape([2, 0])
    var invalid = jj.Noun(List[Int]([2, -3]))
    booleans(invalid, empty)
    booleans(empty, invalid)
    same_storage(jj.Expr["nand", optimize=False].dyad(jj.Noun(3), empty), empty)
    same_storage(jj.Expr["nor", optimize=False].dyad(empty, jj.Noun(3)), empty)


def check_gate_insertion() raises:
    var empty = jj.Noun(List[Float64]())
    same_storage(jj.Expr["and insert", optimize=False].monad(empty), jj.Noun(True))
    same_storage(jj.Expr["or insert", optimize=False].monad(empty), jj.Noun(False))
    var rows = jj.Noun(List[Bool]()).with_shape([0, 2])
    same_storage(jj.Expr["and insert", optimize=False].monad(rows), jj.Noun(List[Bool]([True, True])))
    same_storage(jj.Expr["or insert", optimize=False].monad(rows), jj.Noun(List[Bool]([False, False])))
    for y in [empty.copy(), rows.copy()]:
        assert_equal(diagnostic["nand insert", False, True](y, y), "nand has no empty insertion identity")
        assert_equal(diagnostic["nor insert", False, True](y, y), "nor has no empty insertion identity")
    var matrix = jj.Noun(List[Int]([0, 1, 1, 1, 0, 0])).with_shape([3, 2])
    same_storage(jj.Expr["and insert", optimize=False].monad(matrix), jj.Expr["and insert"].monad(matrix))
    same_storage(jj.Expr["or insert", optimize=False].monad(matrix), jj.Expr["or insert"].monad(matrix))
    same_storage(jj.Expr["nand insert", optimize=False].monad(matrix), jj.Expr["nand insert"].monad(matrix))
    same_storage(jj.Expr["nor insert", optimize=False].monad(matrix), jj.Expr["nor insert"].monad(matrix))


def check_comparisons() raises:
    var large = Int(9_007_199_254_740_992)
    comparisons(
        jj.Noun(List[Int]([Int.MIN, large, large + 1, Int.MAX])).with_shape([2, 2]),
        jj.Noun(List[Int]([Int.MAX, large + 1, large, Int.MIN])).with_shape([2, 2]),
    )
    comparisons(jj.Noun(large + 1), jj.Noun(Float64(large)))
    comparisons(jj.Noun(True), jj.Noun(1))
    var nan = bitcast[DType.float64](UInt64(0x7ff8000000000011))
    var x = jj.Noun(List[Float64]([
        1.0000000000000566, 1.0000000000000568, -0., nan,
        inf[DType.float64](), -inf[DType.float64](),
    ])).with_shape([2, 3])
    var y = jj.Noun(List[Float64]([1., 1., 0., 1., inf[DType.float64](), 0.])).with_shape([2, 3])
    comparisons(x, y)
    comparisons(y, x)
    comparisons(jj.Noun(List[Int]([0, 1])), x)
    comparisons(x, jj.Noun(1.))
    comparisons(jj.Noun(List[Bool]()).with_shape([2, 0, 3]), jj.Noun(9))
    comparisons(jj.Noun(9), jj.Noun(List[Float64]()))

    # Pin the tolerance boundary and unordered relation independently.
    named["unequal"](x, y, jj.Noun(List[Bool]([False, True, False, True, False, True])).with_shape([2, 3]))
    named["greater"](x, y, jj.Noun(List[Bool]([False, True, False, False, False, False])).with_shape([2, 3]))
    named["greater_equal"](x, y, jj.Noun(List[Bool]([True, True, True, False, True, False])).with_shape([2, 3]))
    named["less_equal"](x, y, jj.Noun(List[Bool]([True, False, True, False, True, True])).with_shape([2, 3]))
    named["less_equal"](jj.Noun(nan), jj.Noun(0.), jj.Noun(False))
    named["greater_equal"](jj.Noun(0.), jj.Noun(nan), jj.Noun(False))
    var empty = jj.Noun(List[Int]())
    same_storage(jj.Expr["less_equal insert", optimize=False].monad(empty), jj.Noun(True))
    named["unequal"](jj.Noun(large), jj.Noun(large + 1), jj.Noun(True))


def check_maximum_bits() raises:
    # Sorted numeric patterns distinguish both zero signs and subnormals.
    var patterns = List[UInt64]([
        UInt64(0xfff0000000000000), UInt64(0xbff0000000000000),
        UInt64(0x8000000000000001), UInt64(0x8000000000000000),
        UInt64(0), UInt64(1), UInt64(0x3ff0000000000000), UInt64(0x7ff0000000000000),
    ])
    var numbers = len(patterns)
    patterns.extend(List[UInt64]([
        UInt64(0x7ff8000000000011), UInt64(0xfff8000000000022),
        UInt64(0x7ff0000000000033), UInt64(0xfff0000000000044),
    ]))
    var values = List[Float64]()
    for pattern in patterns:
        values.append(bitcast[DType.float64](pattern))
    var n = len(values)
    var x = jj.Noun(values).with_shape([n, 1])
    var y = jj.Noun(values).with_shape([1, n])
    maximum(x, y)
    var reference = jj.Expr["numpy.maximum", optimize=False].dyad(x, y)
    assert_equal(reference.dims(), [n, n])
    for i in range(n):
        for j in range(n):
            var expected = patterns[max(i, j)]
            if i >= numbers or j >= numbers:
                # Left NaN wins, otherwise the right NaN; signaling NaNs quiet.
                expected = patterns[i if i >= numbers else j] | (UInt64(1) << 51)
            assert_equal(bitcast[DType.uint64](reference.float_values[i * n + j]), expected)
    maximum(jj.Noun(-0.), jj.Noun(0.))
    maximum(jj.Noun(values[10]), jj.Noun(values[11]))
    maximum(jj.Noun(-0.), jj.Noun(values))
    maximum(jj.Noun(values), jj.Noun(-0.))
    maximum(jj.Noun(List[Float64]()).with_shape([2, 0, 3]), jj.Noun(List[Float64]([1., -0., 3.])))
    maximum(jj.Noun(List[Float64]()).with_shape([0, Int.MAX, Int.MAX]), jj.Noun(1.))


def check_diagnostics() raises:
    var bits = jj.Noun(List[Bool]([True, False]))
    var domain = "Boolean operation requires values of 0 or 1"
    for bad in [
        jj.Noun(2), jj.Noun(5e-324), jj.Noun(1.0000000000000568),
        jj.Noun(inf[DType.float64]()), jj.Noun(bitcast[DType.float64](UInt64(0x7ff8000000000011))),
    ]:
        failure["and", And](jj.Noun(False), bad, domain)
        failure["or", Or](bad, jj.Noun(True), domain)
        failure["nand", Nand](bad, bits, domain)
        failure["nor", Nor](bits, bad, domain)
    # Agreement fails before an invalid atom is converted to a Boolean.
    var short = jj.Noun(List[Int]([2]))
    var agreement = "shape agreement failed: vector lengths 1 and 2 differ"
    failure["and", And](short, bits, agreement)
    failure["or", Or](short, bits, agreement)
    failure["nand", Nand](short, bits, agreement)
    failure["nor", Nor](short, bits, agreement)
    failure["unequal", Unequal](short, bits, agreement)
    failure["less_equal", LessEqual](short, bits, agreement)
    failure["greater", Greater](short, bits, agreement)
    failure["greater_equal", GreaterEqual](short, bits, agreement)

    var rank = jj.Noun(1.)
    rank.rank = -1
    var storage = jj.Noun(1.)
    storage.int_values.append(1)
    var shape = jj.Noun(List[Float64]([1., 2.])).with_shape([1, 2])
    shape._dimensions[1] = 3
    # Native maximum validates the left input completely before the right.
    maximum_failure(rank, jj.Noun(1), "malformed Float64 noun rank")
    maximum_failure(jj.Noun(1), rank, "numpy kernels require Float64 nouns")
    maximum_failure(storage, shape, "malformed Float64 noun storage")
    maximum_failure(shape, storage, "malformed Float64 noun shape")
    var pair = jj.Noun(List[Float64]([1., 2.]))
    maximum_failure(pair, jj.Noun(List[Int]([1, 2, 3])), "numpy kernels require Float64 nouns")
    maximum_failure(pair, jj.Noun(List[Float64]([1., 2., 3.])), "numpy broadcast shape mismatch")


def check_aliases_and_valence() raises:
    var x = jj.Noun(List[Bool]([True, False, True, False])).with_shape([2, 2])
    var y = jj.Noun(List[Bool]([False, True, True, False])).with_shape([2, 2])
    check["*.", And](x, y)
    check["+.", Or](x, y)
    check["*:", Squared](x, y)
    check["+:", Doubled](x, y)
    check["~:", Unequal](x, y)
    check[">", Greater](x, y)
    check["<:", LessEqual](x, y)
    check[">:", GreaterEqual](x, y)
    # The same glyph still has its original numeric monad.
    var numeric = jj.Noun(List[Int]([-2, 0, 3]))
    same_storage(jj.Expr["*:", optimize=False].monad(numeric), Squared.monad(numeric))
    same_storage(jj.Expr["+:", optimize=False].monad(numeric), Doubled.monad(numeric))
    same_storage(jj.Expr[">:", optimize=False].monad(numeric), GreaterEqual.monad(numeric))
    same_storage(jj.Expr["<:", optimize=False].monad(numeric), LessEqual.monad(numeric))
    assert_equal(diagnostic["less_equal", False, True](x, y), "'less_equal' takes two arguments")
    assert_equal(diagnostic["nand", False, True](x, y), "'nand' takes two arguments")
    assert_equal(diagnostic["nor", False, True](x, y), "'nor' takes two arguments")
    assert_equal(diagnostic["greater_equal", False, True](x, y), "'greater_equal' takes two arguments")
    assert_equal(diagnostic["unequal", False, True](x, y), "unequal monad is unsupported")
    assert_equal(diagnostic["greater", False, True](x, y), "greater monad is unsupported")
    assert_equal(diagnostic["numpy.maximum", False, True](x, y), "numpy_maximum requires two arguments")
    assert_equal(diagnostic["square"](x, y), "'square' takes one argument")
    assert_equal(diagnostic["double"](x, y), "'double' takes one argument")
    assert_equal(diagnostic["increment"](x, y), "'increment' takes one argument")
    comptime assert _Verb["square", jj.Expr["square"].ast.root, False, False].dyadic_definition == -1
    comptime assert _Verb["double", jj.Expr["double"].ast.root, False, False].dyadic_definition == -1
    comptime assert _Verb["increment", jj.Expr["increment"].ast.root, False, False].dyadic_definition == -1


def main() raises:
    check_booleans()
    check_gate_insertion()
    check_comparisons()
    check_maximum_bits()
    check_diagnostics()
    check_aliases_and_valence()
    print("Dyadic bodies preserve native bits, agreement, diagnostics, and valence.")
