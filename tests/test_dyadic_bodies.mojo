"""Dyadic bodies preserve native bits, agreement, diagnostics, and valence."""

from std.collections import List
from std.math import inf
from std.memory import bitcast
from std.sys import size_of
from std.testing import assert_equal, assert_true

import mojj as jj
from mojj._numpy_verbs import NumpyVerb
from mojj._recipes import _BODIES
from mojj._syntax import Kind
from mojj._verb_base import Verb, WHOLE_NOUN_RANK
from mojj.array_modifiers import Prefix, Rank
from mojj.predicates import And, Equal, Greater, GreaterEqual, LessEqual, Nand, Nor, Or, Unequal
from mojj.arrays import Drop, Laminate, RavelAppend, Stitch
from mojj.real_verbs import CeilingMax
from mojj.nouns import NounDType
from mojj.strings import _Verb, _fits_stitch_cells
from mojj.verbs import Doubled, Insert, Plus, Squared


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
    check["equal", Equal](x, y)
    check["unequal", Unequal](x, y)
    check["less_equal", LessEqual](x, y)
    check["greater", Greater](x, y)
    check["greater_equal", GreaterEqual](x, y)


def extrema_ranks[word: StringLiteral]() raises:
    comptime Reference = _Verb[word, jj.Expr[word].ast.root, False, False]
    assert_equal(Reference.monad_rank(), WHOLE_NOUN_RANK)
    assert_equal(Reference.left_rank(), WHOLE_NOUN_RANK)
    assert_equal(Reference.right_rank(), WHOLE_NOUN_RANK)
    for rank in [0, 1, 3]:
        assert_equal(Reference.monad_cell_rank(rank), rank)
        assert_equal(Reference.left_cell_rank(rank), rank)
        assert_equal(Reference.right_cell_rank(rank), rank)


def extrema(x: jj.Noun, y: jj.Noun) raises:
    extrema_ranks["numpy.minimum"]()
    extrema_ranks["numpy.maximum"]()
    named["numpy.minimum"](x, y, jj.numpy_minimum(x, y))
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


def check_extrema_failure[word: StringLiteral](x: jj.Noun, y: jj.Noun, expected: String) raises:
    var native = ""
    try:
        comptime if word == "numpy.minimum":
            _ = jj.numpy_minimum(x, y)
        else:
            _ = jj.numpy_maximum(x, y)
    except error:
        native = String(error)
    assert_equal(native, expected)
    assert_equal(diagnostic[word](x, y), expected)
    assert_equal(diagnostic[word, True](x, y), expected)


def extrema_failure(x: jj.Noun, y: jj.Noun, expected: String) raises:
    check_extrema_failure["numpy.minimum"](x, y, expected)
    check_extrema_failure["numpy.maximum"](x, y, expected)


def check_maximum() raises:
    var atoms = [
        jj.Noun(False), jj.Noun(True), jj.Noun(Int.MIN), jj.Noun(Int.MAX),
        jj.Noun(9007199254740993), jj.Noun(9007199254740992), jj.Noun(-1),
        jj.Noun(-0.), jj.Noun(0.), jj.Noun(1.), jj.Noun(1.0000000000000002),
        jj.Noun(-inf[DType.float64]()), jj.Noun(inf[DType.float64]()),
        jj.Noun(bitcast[DType.float64](UInt64(0xfff8000000000011))),
        jj.Noun(bitcast[DType.float64](UInt64(0x7ff0000000000042))),
    ]
    for i in range(len(atoms)):
        for j in range(len(atoms)):
            check["max", CeilingMax](atoms[i], atoms[j])
    var bits = jj.Noun(List[Bool]([True, False]))
    var data = jj.Noun(List[Int]([Int.MIN, 1, -1, Int.MAX])).with_shape([2, 2])
    var floats = jj.Noun(List[Float64]([-0., 0.]))
    var arrays = [bits.copy(), data.copy(), floats.copy()]
    for i in range(len(arrays)):
        for j in range(len(arrays)):
            check["max", CeilingMax](arrays[i], arrays[j])
        for y in [jj.Noun(List[Bool]()), jj.Noun(List[Int]()), jj.Noun(List[Float64]())]:
            check["max", CeilingMax](arrays[i], y.with_shape([2, 2, 0]))
    failure["max", CeilingMax](bits, jj.Noun(List[Int]([Int.MIN])),
                               "shape agreement failed: vector lengths 2 and 1 differ")
    check[">.", CeilingMax](data, floats)
    check["maximum", CeilingMax](bits, bits)


def check_addition() raises:
    comptime Ref = _Verb["+", jj.Expr["+"].ast.root, False, False]
    comptime entry = _BODIES[Ref.dyadic_definition]
    comptime assert entry.word == "plus" and entry.phrase == "left minus (negate of right)"
    comptime assert entry.integral_phrase.value() == "(_1 bind minus) of (((_1 bind minus) of left) minus right)"
    var overflow = "Int overflow in addition"
    # Negating Int.MIN would fail even in a valid sum. Reflect around -1/2.
    for x in [Int.MIN, Int.MIN + 1, -1, 0, 1, Int.MAX - 1, Int.MAX]:
        for y in [Int.MIN, Int.MIN + 1, -1, 0, 1, Int.MAX - 1, Int.MAX]:
            var total = Int128(x) + Int128(y)
            if total < Int128(Int.MIN) or total > Int128(Int.MAX):
                failure["plus", Plus](jj.Noun(x), jj.Noun(y), overflow)
            else:
                named["plus"](jj.Noun(x), jj.Noun(y), jj.Noun(Int(total)))
        for y in [0., -0., -0.5, Float64(1 << 53)]:
            check["plus", Plus](jj.Noun(x), jj.Noun(y))
            check["+", Plus](jj.Noun(y), jj.Noun(x))
    check["+", Plus](jj.Noun(Int.MAX), jj.Noun(Int.MIN))
    var bits = jj.Noun(List[Bool]([False, True]))
    named["plus"](bits, bits, jj.Noun(List[Int]([0, 2])))
    check["plus", Plus](bits, jj.Noun(Int.MIN))
    failure["+", Plus](jj.Noun(Int.MAX), bits, overflow)
    var a = jj.Noun(List[Int]([Int.MIN, 0, -1, Int.MAX])).with_shape([2, 2])
    # Leading agreement pairs a vector with rows. Only the last sum overflows.
    failure["plus", Plus](a, bits, overflow)
    check["plus", Plus](a, jj.Noun(List[Int]([1, -1])))
    check["plus", Plus](bits, jj.Noun(List[Float64]([0., -0., 1., -1.])).with_shape([2, 2]))
    var empty = jj.Noun(List[Int]()).with_shape([2, 0])
    check["plus", Plus](empty, jj.Noun(Int.MIN))
    check["plus", Plus](bits, empty)
    check["plus", Plus](jj.Noun(-0.), empty)
    failure["plus", Plus](bits, jj.Noun(List[Int]([Int.MIN])),
                          "shape agreement failed: vector lengths 2 and 1 differ")
    var unknown = jj.Noun(1)
    unknown.dtype = NounDType(99)
    failure["plus", Plus](unknown, bits, "Plus dyad received an unsupported noun dtype")
    failure["plus", Plus](a, unknown, "Plus dyad received an unsupported noun dtype")
    # Native arithmetic ignores inactive storage.
    var extra = jj.Noun(Int.MIN)
    extra.bool_values.append(False)
    check["plus", Plus](jj.Noun(0), extra)


def check_numpy_floats[word: StringLiteral, Native: Verb]() raises:
    var nan = bitcast[DType.float64](UInt64(0x7ff8000000000011))
    var signaling = bitcast[DType.float64](UInt64(0xfff0000000000022))
    var infinity = inf[DType.float64]()
    var x = jj.Noun(List[Float64]([
        -0., -0., 0., 1., -1., nan, signaling, infinity,
        -infinity, 5.e-324, 1.e308, -1.e308, 1., 0., nan, signaling,
    ])).with_shape([4, 4])
    var y = jj.Noun(List[Float64]([
        0., -0., -0., 0., -0., 1., nan, -infinity,
        infinity, 5.e-324, 1.e308, 1.e308, nan, signaling, signaling, nan,
    ])).with_shape([4, 4])
    check[word, Native](x, y)
    check[word, Native](y, x)
    for i in range(x.length()):
        check[word, Native](x.at(i), y.at(i))
    check[word, Native](x, jj.Noun(-0.))
    check[word, Native](jj.Noun(-0.), x)
    var a = jj.Noun(List[Float64]([1., 2., 3., 4., 5., 6.])).with_shape([2, 1, 3])
    var b = jj.Noun(List[Float64]([1., -2., 0., -0.])).with_shape([1, 4, 1])
    check[word, Native](a, b)
    check[word, Native](b, a)
    var row = jj.Noun(List[Float64]([3., 2., 1.]))
    check[word, Native](a, row)
    check[word, Native](row, a)
    for empty in [
        jj.Noun(List[Float64]()),
        jj.Noun(List[Float64]()).with_shape([2, 0, 3]),
        jj.Noun(List[Float64]()).with_shape([Int.MAX, Int.MAX, 0]),
    ]:
        check[word, Native](empty, jj.Noun(-0.))
        check[word, Native](jj.Noun(-0.), empty)
    var empty = jj.Noun(List[Float64]()).with_shape([2, 0, 3])
    check[word, Native](empty, row)
    check[word, Native](row, empty)


def check_numpy_integers[word: StringLiteral, kind: Kind]() raises:
    comptime Native = NumpyVerb[kind]
    for left in [False, True]:
        comptime if kind != Kind.NUMPY_SUBTRACT:
            for right in [False, True]:
                check[word, Native](jj.Noun(left), jj.Noun(right))
        for n in [Int.MIN, -1, 0, 1, Int.MAX]:
            check[word, Native](jj.Noun(left), jj.Noun(n))
            check[word, Native](jj.Noun(n), jj.Noun(left))
    check[word, Native](jj.Noun(Int.MIN), jj.Noun(-1))
    check[word, Native](jj.Noun(Int.MAX), jj.Noun(2))

    # The length-two argument pairs with columns, even for a square array.
    var a = jj.Noun(List[Int]([1, 2, 3, Int.MAX])).with_shape([2, 2])
    var b = jj.Noun(List[Int]([3, 2]))
    var mask = jj.Noun(List[Bool]([False, True]))
    var col = jj.Noun(List[Bool]([True, False])).with_shape([2, 1])
    check[word, Native](a, b)
    check[word, Native](b, a)
    check[word, Native](mask, a)
    check[word, Native](a, mask)
    comptime if kind != Kind.NUMPY_SUBTRACT:
        check[word, Native](col, mask)
        check[word, Native](mask, col)
    check[word, Native](col, b)
    check[word, Native](b, col)
    var result = jj.Expr[word, optimize=False].dyad(a, b)
    comptime if kind == Kind.NUMPY_MULTIPLY:
        same_storage(result, jj.Noun(List[Int]([3, 4, 9, -2])).with_shape([2, 2]))
    result.int_values[0] = 0
    assert_equal(a.int_values[0], 1)
    assert_equal(b.int_values[0], 3)
    var large = jj.Noun(List[Int]([Int.MAX, Int.MIN, 0]))
    check[word, Native](large, jj.Noun(-1))
    check[word, Native](jj.Noun(2), large)

    # Mixed addition/subtraction wrap only after a successful output prefix.
    # Alternating singleton axes also distinguish trailing from leading agreement.
    var edges = jj.Noun(List[Int]([0, 1, Int.MAX, Int.MIN])).with_shape([2, 1, 2])
    var flags = jj.Noun(List[Bool]([False, True])).with_shape([2, 1])
    check[word, Native](edges, flags)
    check[word, Native](flags, edges)
    var empty = jj.Noun(List[Bool]()).with_shape([0, 2])
    comptime if kind != Kind.NUMPY_SUBTRACT:
        check[word, Native](empty, mask)
        check[word, Native](mask, empty)
    check[word, Native](b, empty)
    check[word, Native](empty, b)
    check[word, Native](jj.Noun(List[Int]()), jj.Noun(Int.MIN))
    check[word, Native](jj.Noun(Int.MIN), jj.Noun(List[Int]()))


def check_numpy_arithmetic_errors[word: StringLiteral, kind: Kind]() raises:
    comptime Native = NumpyVerb[kind]
    var dtype = (
        "NumPy arithmetic operands require Float64 or Int64 nouns of the same dtype"
        " or one Bool and one Int64 noun"
    )
    comptime if kind == Kind.NUMPY_DIVIDE:
        dtype = "numpy kernels require Float64 nouns"
    var floats = jj.Noun(List[Float64]())
    for x in [jj.Noun(2), jj.Noun(True), jj.Noun(List[Int]()), jj.Noun(List[Bool]())]:
        failure[word, Native](x, floats, dtype)
        failure[word, Native](floats, x, dtype)
        comptime if kind == Kind.NUMPY_DIVIDE:
            failure[word, Native](x, x, dtype)
    comptime if kind == Kind.NUMPY_SUBTRACT:
        failure[word, Native](jj.Noun(False), jj.Noun(True), dtype)
        failure[word, Native](jj.Noun(List[Bool]()), jj.Noun(List[Bool]()), dtype)
    elif kind == Kind.NUMPY_DIVIDE:
        failure[word, Native](jj.Noun(False), jj.Noun(2), dtype)
        failure[word, Native](jj.Noun(2), jj.Noun(False), dtype)
    var float_table = jj.Noun(List[Float64]([1., 2., 3., 4., 5., 6.])).with_shape([2, 3])
    failure[word, Native](float_table, jj.Noun(List[Float64]([1., 2.])), "numpy broadcast shape mismatch")
    failure[word, Native](jj.Noun(List[Float64]()).with_shape([0, 3]),
                          jj.Noun(List[Float64]()).with_shape([0, 2]), "numpy broadcast shape mismatch")
    float_table._dimensions[0] = 3
    failure[word, Native](float_table, jj.Noun(0.), "malformed Float64 noun shape")
    failure[word, Native](jj.Noun(0.), float_table, "malformed Float64 noun shape")
    var stale = jj.Noun(0.)
    stale.int_values.append(0)
    failure[word, Native](stale, floats, "malformed Float64 noun storage")
    failure[word, Native](floats, stale, "malformed Float64 noun storage")
    var unknown = jj.Noun(0)
    unknown.dtype = NounDType(99)
    failure[word, Native](unknown, floats, dtype)
    failure[word, Native](floats, unknown, dtype)
    comptime if kind != Kind.NUMPY_DIVIDE:
        var table = jj.Noun(List[Int]([1, 2, 3, 4, 5, 6])).with_shape([2, 3])
        for y in [jj.Noun(List[Int]([2, 3])), jj.Noun(List[Bool]([False, True]))]:
            failure[word, Native](table, y, "numpy broadcast shape mismatch")
            failure[word, Native](y, table, "numpy broadcast shape mismatch")
        var mask = jj.Noun(False)
        mask.int_values.append(0)
        table._dimensions[0] = 3
        # Mixed broadcasting validates the mask first in either order.
        failure[word, Native](table, mask, "malformed Bool noun storage")
        failure[word, Native](mask, table, "malformed Bool noun storage")
        failure[word, Native](table, jj.Noun(0), "malformed Int64 noun shape")
        failure[word, Native](jj.Noun(0), table, "malformed Int64 noun shape")
        failure[word, Native](table, floats, dtype)
    var monad = Native.describe() + " requires two arguments"
    assert_equal(diagnostic[word, False, True](floats, floats), monad)
    assert_equal(diagnostic[word, True, True](floats, floats), monad)


def check_numpy_arithmetic[word: StringLiteral, kind: Kind]() raises:
    comptime Ref = _Verb[word, jj.Expr[word].ast.root, False, False]
    comptime entry = _BODIES[Ref.dyadic_definition]
    comptime if kind == Kind.NUMPY_ADD:
        comptime assert entry.phrase == "plus" and entry.integral_phrase.value() == "plus"
        comptime assert entry.boolean_phrase.value() == "or"
    elif kind == Kind.NUMPY_SUBTRACT:
        comptime assert entry.phrase == "minus" and not entry.integral_phrase
        comptime assert not entry.boolean_phrase
    elif kind == Kind.NUMPY_MULTIPLY:
        comptime assert entry.phrase == "times" and entry.integral_phrase.value() == "times"
        comptime assert entry.boolean_phrase.value() == "and"
    else:
        comptime assert kind == Kind.NUMPY_DIVIDE and entry.phrase == "divide"
    check_numpy_floats[word, NumpyVerb[kind]]()
    comptime if kind != Kind.NUMPY_DIVIDE:
        check_numpy_integers[word, kind]()
    check_numpy_arithmetic_errors[word, kind]()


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
    named["equal"](x, y, jj.Noun(List[Bool]([True, False, True, False, True, False])).with_shape([2, 3]))
    named["unequal"](x, y, jj.Noun(List[Bool]([False, True, False, True, False, True])).with_shape([2, 3]))
    named["greater"](x, y, jj.Noun(List[Bool]([False, True, False, False, False, False])).with_shape([2, 3]))
    named["greater_equal"](x, y, jj.Noun(List[Bool]([True, True, True, False, True, False])).with_shape([2, 3]))
    named["less_equal"](x, y, jj.Noun(List[Bool]([True, False, True, False, True, True])).with_shape([2, 3]))
    named["less_equal"](jj.Noun(nan), jj.Noun(0.), jj.Noun(False))
    named["greater_equal"](jj.Noun(0.), jj.Noun(nan), jj.Noun(False))
    var empty = jj.Noun(List[Int]())
    same_storage(jj.Expr["less_equal insert", optimize=False].monad(empty), jj.Noun(True))
    named["unequal"](jj.Noun(large), jj.Noun(large + 1), jj.Noun(True))
    named["equal"](jj.Noun(large), jj.Noun(large + 1), jj.Noun(False))

    for raw in [UInt64(0x7ff0000000000001), UInt64(0xfff0000000000011)]:
        var signaling = jj.Noun(bitcast[DType.float64](raw))
        named["equal"](signaling, signaling, jj.Noun(False))
        check["equal", Equal](signaling, y)
        check["equal", Equal](x, signaling)
    var wide = jj.Noun(List[Int]()).with_shape([Int.MAX, Int.MAX, 0])
    check["equal", Equal](wide, jj.Noun(Int.MAX))
    check["equal", Equal](jj.Noun(Int.MIN), wide)

    # The registered name retains Equal's ranks and empty insertion identity.
    for data in [x.copy(), jj.Noun(List[Int]()).with_shape([0, 3]), empty.copy()]:
        same_storage(jj.Expr["equal rank 1", optimize=False].dyad(data, data),
                     Rank[Equal, 1].dyad(data, data))
        same_storage(jj.Expr["equal insert", optimize=False].monad(data), Insert[Equal].monad(data))
        same_storage(jj.Expr["(equal insert) prefix", optimize=False].monad(data),
                     Prefix[Insert[Equal]].monad(data))


def extrema_bits[word: StringLiteral](x: jj.Noun, y: jj.Noun, patterns: List[UInt64], numbers: Int) raises:
    var n = len(patterns)
    var reference = jj.Expr[word, optimize=False].dyad(x, y)
    assert_equal(reference.dims(), [n, n])
    for i in range(n):
        for j in range(n):
            var expected = patterns[min(i, j) if word == "numpy.minimum" else max(i, j)]
            if i >= numbers or j >= numbers:
                # The first NaN wins, with its quiet bit set.
                expected = patterns[i if i >= numbers else j] | (UInt64(1) << 51)
            assert_equal(bitcast[DType.uint64](reference.float_values[i * n + j]), expected)


def check_extrema_bits() raises:
    # Sorted patterns distinguish both zero signs, subnormals, infinities,
    # and each NaN's sign, payload, and signaling bit.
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
    extrema(x, y)
    # Repeat without signaling NaNs on the right to exercise the pair body.
    var regular = List[Float64]()
    for j in range(n - 2):
        regular.append(values[j])
    extrema(x, jj.Noun(regular))
    extrema_bits["numpy.minimum"](x, y, patterns, numbers)
    extrema_bits["numpy.maximum"](x, y, patterns, numbers)
    extrema(jj.Noun(-0.), jj.Noun(0.))
    extrema(jj.Noun(values[10]), jj.Noun(values[11]))
    extrema(jj.Noun(-0.), jj.Noun(values))
    extrema(jj.Noun(values), jj.Noun(-0.))
    extrema(jj.Noun(List[Float64]([3., -3.])).with_shape([1, 2, 1]),
            jj.Noun(List[Float64]([1., -2., 4., 1., -2., 4.])).with_shape([3, 1, 2]))
    extrema(jj.Noun(List[Float64]()).with_shape([2, 0, 3]), jj.Noun(List[Float64]([1., -0., 3.])))
    for dims in [List[Int]([0, Int.MAX, Int.MAX]), List[Int]([Int.MAX, 0, Int.MAX]), List[Int]([Int.MAX, Int.MAX, 0])]:
        var empty = jj.Noun(List[Float64]()).with_shape(dims)
        extrema(empty, jj.Noun(1.))
        extrema(jj.Noun(-0.), empty)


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
    failure["equal", Equal](short, bits, agreement)
    failure["equal", Equal](bits, short, "shape agreement failed: vector lengths 2 and 1 differ")
    failure["equal", Equal](
        jj.Noun(List[Int]()).with_shape([0, 3]), jj.Noun(List[Int]()).with_shape([0, 2]),
        "shape agreement failed: axis 1 has lengths 3 and 2",
    )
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
    # Each native extremum validates the left input completely before the right.
    extrema_failure(rank, jj.Noun(1), "malformed Float64 noun rank")
    extrema_failure(jj.Noun(1), rank, "numpy kernels require Float64 nouns")
    extrema_failure(storage, shape, "malformed Float64 noun storage")
    extrema_failure(shape, storage, "malformed Float64 noun shape")
    var pair = jj.Noun(List[Float64]([1., 2.]))
    extrema_failure(pair, jj.Noun(List[Int]([1, 2, 3])), "numpy kernels require Float64 nouns")
    extrema_failure(pair, jj.Noun(List[Float64]([1., 2., 3.])), "numpy broadcast shape mismatch")


def check_aliases_and_valence() raises:
    var x = jj.Noun(List[Bool]([True, False, True, False])).with_shape([2, 2])
    var y = jj.Noun(List[Bool]([False, True, True, False])).with_shape([2, 2])
    check["*.", And](x, y)
    check["+.", Or](x, y)
    check["*:", Squared](x, y)
    check["+:", Doubled](x, y)
    check["=", Equal](x, y)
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
    assert_equal(diagnostic["equal", False, True](x, y), "equal monad is unsupported")
    assert_equal(diagnostic["unequal", False, True](x, y), "unequal monad is unsupported")
    assert_equal(diagnostic["greater", False, True](x, y), "greater monad is unsupported")
    extrema_failure(jj.Noun(List[Float64]()).with_shape([0, 3]),
                    jj.Noun(List[Float64]()).with_shape([0, 2]), "numpy broadcast shape mismatch")
    assert_equal(diagnostic["numpy.minimum", False, True](x, y), "numpy_minimum requires two arguments")
    assert_equal(diagnostic["numpy.minimum", True, True](x, y), "numpy_minimum requires two arguments")
    assert_equal(diagnostic["numpy.maximum", False, True](x, y), "numpy_maximum requires two arguments")
    assert_equal(diagnostic["square"](x, y), "'square' takes one argument")
    assert_equal(diagnostic["double"](x, y), "'double' takes one argument")
    assert_equal(diagnostic["increment"](x, y), "'increment' takes one argument")
    comptime assert _Verb["square", jj.Expr["square"].ast.root, False, False].dyadic_definition == -1
    comptime assert _Verb["double", jj.Expr["double"].ast.root, False, False].dyadic_definition == -1
    comptime assert _Verb["increment", jj.Expr["increment"].ast.root, False, False].dyadic_definition == -1


comptime DYADIC_STITCH_BODY = "append rank _1"
comptime STITCH_LEADING_ERROR = "stitch requires agreeing leading item counts"
comptime RANK_FRAME_ERROR = "rank frame agreement failed"
comptime SHAPE_ATOM_OVERFLOW = "shape atom count overflows Int"
comptime STORAGE_BYTE_OVERFLOW = "array storage byte count overflows Int"
comptime AXIS_ADD_OVERFLOW = "Int overflow in append"
comptime NEGATIVE_AXIS_ERROR = "shape axes must be nonnegative"
comptime SWEEP_AXIS_RADIX = 3
comptime SWEEP_RANK_COUNT = 4
comptime LAMINATE_BODY = "append bind ((((reshape bind 1) of (0 bind less) of tally of shape) append shape) reshape ravel)"


def check_named_stitch(x: jj.Noun, y: jj.Noun) raises:
    check["stitch", Stitch](x, y)
    named[",."](x, y, Stitch.dyad(x, y))


def check_join_pair(x: jj.Noun, y: jj.Noun) raises:
    check["laminate", Laminate](x, y)
    var stacked = Laminate.dyad(x, y)
    named[",:"](x, y, stacked)
    same_storage(jj.Expr[LAMINATE_BODY, optimize=False].dyad(x, y), stacked)
    same_storage(jj.Expr[LAMINATE_BODY].dyad(x, y), stacked)
    if not x.is_scalar() and not y.is_scalar() and x.axis_length(0) != y.axis_length(0):
        failure["stitch", Stitch](x, y, STITCH_LEADING_ERROR)
        assert_equal(diagnostic[",."](x, y), STITCH_LEADING_ERROR)
        assert_equal(diagnostic[DYADIC_STITCH_BODY](x, y), RANK_FRAME_ERROR)
        assert_equal(diagnostic[DYADIC_STITCH_BODY, True](x, y), RANK_FRAME_ERROR)
        assert_true(not _fits_stitch_cells(x, y))
        return
    var native = Stitch.dyad(x, y)
    same_storage(jj.Expr[DYADIC_STITCH_BODY, optimize=False].dyad(x, y), native)
    same_storage(jj.Expr[DYADIC_STITCH_BODY].dyad(x, y), native)
    check_named_stitch(x, y)
    if x.is_float64() or y.is_float64():
        assert_true(native.dtype == NounDType.FLOAT64)
    elif x.is_int() or y.is_int():
        assert_true(native.dtype == NounDType.INT)
    else:
        assert_true(native.dtype == NounDType.BOOL)
    assert_equal(_fits_stitch_cells(x, y), x.length() != 0 and y.length() != 0)


def append_shape_variants(mut nouns: List[jj.Noun], dims: List[Int], atoms: Int) raises:
    var ints = List[Int]()
    var floats = List[Float64]()
    var bools = List[Bool]()
    var patterns = List[UInt64]([
        UInt64(0x8000000000000000), UInt64(0),
        UInt64(0x7ff8000000000011), UInt64(0xfff0000000000022),
        UInt64(0x0000000000000001), UInt64(0x8000000000000001),
        UInt64(0x7ff0000000000000), UInt64(0xfff0000000000000),
    ])
    for i in range(atoms):
        ints.append(Int.MIN + i if i % 2 == 0 else Int.MAX - i)
        floats.append(bitcast[DType.float64](patterns[i % len(patterns)]))
        bools.append(i % 3 == 1)
    nouns.append(jj.Noun(ints^).with_shape(dims))
    nouns.append(jj.Noun(floats^).with_shape(dims))
    nouns.append(jj.Noun(bools^).with_shape(dims))


def check_join_shapes() raises:
    # 40 shapes: ranks 0...3, each axis 0...2. Three dtypes gives 120
    # canonical nouns and 14,400 ordered dtype/shape pairs. A result has at
    # most 16 atoms, so raw rank prototypes and frame loops stay bounded.
    var nouns = List[jj.Noun]()
    var shape_codes = 1
    for rank in range(SWEEP_RANK_COUNT):
        for code in range(shape_codes):
            var pending = code
            var dims = List[Int]()
            var atoms = 1
            for _ in range(rank):
                var extent = pending % SWEEP_AXIS_RADIX
                pending //= SWEEP_AXIS_RADIX
                dims.append(extent)
                atoms *= extent
            append_shape_variants(nouns, dims, atoms)
        shape_codes *= SWEEP_AXIS_RADIX
    assert_equal(len(nouns), 120)
    for i in range(len(nouns)):
        for j in range(len(nouns)):
            check_join_pair(nouns[i], nouns[j])


def check_scalar_pair(x: jj.Noun, y: jj.Noun, expected: jj.Noun) raises:
    # All three joins share the scalar implementation. Check literal results
    # independently of the ranked and bonded reference phrases.
    same_storage(RavelAppend.dyad(x, y), expected)
    same_storage(Stitch.dyad(x, y), expected)
    same_storage(Laminate.dyad(x, y), expected)


def check_stitch_fill_and_scalars() raises:
    check_scalar_pair(jj.Noun(False), jj.Noun(True), jj.Noun(List[Bool]([False, True])))
    check_scalar_pair(jj.Noun(True), jj.Noun(Int.MIN), jj.Noun(List[Int]([1, Int.MIN])))
    check_scalar_pair(jj.Noun(Int.MAX), jj.Noun(False), jj.Noun(List[Int]([Int.MAX, 0])))
    var nan = bitcast[DType.float64](UInt64(0xfff8000000001234))
    check_scalar_pair(jj.Noun(nan), jj.Noun(-0.), jj.Noun(List[Float64]([nan, -0.])))
    check_scalar_pair(jj.Noun(-0.), jj.Noun(True), jj.Noun(List[Float64]([-0., 1.])))
    check_scalar_pair(jj.Noun(9007199254740993), jj.Noun(-0.),
                      jj.Noun(List[Float64]([9007199254740992., -0.])))

    var x = jj.Noun(List[Int]([1, 2])).with_shape([1, 2, 1])
    var y = jj.Noun(List[Int]([3, 4])).with_shape([1, 1, 2])
    var filled = jj.Noun(List[Int]([1, 0, 2, 0, 3, 4])).with_shape([1, 3, 2])
    same_storage(Stitch.dyad(x, y), filled)
    same_storage(jj.Expr[DYADIC_STITCH_BODY, optimize=False].dyad(x, y), filled)

    y = jj.Noun(List[Int]([1, 2, 3, 4])).with_shape([1, 2, 2])
    var extended = jj.Noun(List[Int]([9, 9, 1, 2, 3, 4])).with_shape([1, 3, 2])
    for atom in [jj.Noun(9), jj.Noun(List[Int]([9]))]:
        same_storage(Stitch.dyad(atom, y), extended)
        same_storage(jj.Expr[DYADIC_STITCH_BODY, optimize=False].dyad(atom, y), extended)

    # Both dyadic paths construct fresh storage; no scalar-slot repair is
    # needed, including accepted inactive scalar fields.
    var scalar = jj.Noun(-0.)
    scalar.int_value = 91
    scalar.bool_value = True
    for other in [jj.Noun(inf[DType.float64]()), y.copy()]:
        check_join_pair(scalar, other)
        check_join_pair(other, scalar)


def check_stitch_safe_counterexamples() raises:
    var seven = jj.Noun(7)
    # All the raw-body calls here fail before any huge allocation.
    var empty = jj.Noun(List[Int]()).with_shape([0, Int.MAX, 2])
    assert_true(not _fits_stitch_cells(empty, seven))
    assert_equal(native_error[Stitch](empty, seven), AXIS_ADD_OVERFLOW)
    assert_equal(diagnostic["stitch"](empty, seven), AXIS_ADD_OVERFLOW)
    assert_equal(diagnostic["stitch", True](empty, seven), AXIS_ADD_OVERFLOW)
    assert_equal(diagnostic[DYADIC_STITCH_BODY](empty, seven), SHAPE_ATOM_OVERFLOW)
    assert_equal(diagnostic[DYADIC_STITCH_BODY, True](empty, seven), SHAPE_ATOM_OVERFLOW)

    empty = jj.Noun(List[Int]()).with_shape([0, 0, Int.MAX, 2])
    check_named_stitch(empty, seven)
    same_storage(Stitch.dyad(empty, seven), jj.Noun(List[Int]()).with_shape([0, 1, Int.MAX, 2]))
    assert_equal(diagnostic[DYADIC_STITCH_BODY](empty, seven), SHAPE_ATOM_OVERFLOW)
    assert_equal(diagnostic[DYADIC_STITCH_BODY, True](empty, seven), SHAPE_ATOM_OVERFLOW)

    var wide = Int.MAX // size_of[Int]() + 1
    empty = jj.Noun(List[Int]()).with_shape([0, 0, wide])
    check_named_stitch(empty, seven)
    assert_equal(diagnostic[DYADIC_STITCH_BODY](empty, seven), STORAGE_BYTE_OVERFLOW)
    assert_equal(diagnostic[DYADIC_STITCH_BODY, True](empty, seven), STORAGE_BYTE_OVERFLOW)
    empty = jj.Noun(List[Int]()).with_shape([size_of[Int]() + 1, 0, wide])
    assert_equal(native_error[Stitch](empty, seven), SHAPE_ATOM_OVERFLOW)
    assert_equal(diagnostic["stitch"](empty, seven), SHAPE_ATOM_OVERFLOW)
    assert_equal(diagnostic[DYADIC_STITCH_BODY](empty, seven), STORAGE_BYTE_OVERFLOW)
    assert_equal(diagnostic[DYADIC_STITCH_BODY, True](empty, seven), STORAGE_BYTE_OVERFLOW)

    # Native stitch returns an empty shape before inspecting this malformed
    # negative item extent; rank tries to construct its prototype first.
    empty = jj.Noun(List[Int]()).with_shape([0, 1])
    empty._dimensions[1] = -1
    assert_true(not _fits_stitch_cells(empty, seven))
    check_named_stitch(empty, seven)
    same_storage(Stitch.dyad(empty, seven), jj.Noun(List[Int]()).with_shape([0, 0]))
    assert_equal(diagnostic[DYADIC_STITCH_BODY](empty, seven), NEGATIVE_AXIS_ERROR)
    assert_equal(diagnostic[DYADIC_STITCH_BODY, True](empty, seven), NEGATIVE_AXIS_ERROR)


def check_stitch_dangerous_empty_fallbacks() raises:
    var seven = jj.Noun(7)
    # Do not execute the raw rank body on any fixture in this function.
    # [0, MAX-1] would allocate MAX-1 prototype atoms; [MAX, 0, 0] would
    # iterate MAX empty source cells and retain MAX empty result cells.
    for dims in [List[Int]([0, Int.MAX - 1]), List[Int]([Int.MAX, 0, 0])]:
        var empty = jj.Noun(List[Bool]()).with_shape(dims)
        assert_true(not _fits_stitch_cells(empty, seven))
        check_named_stitch(empty, seven)

    # Malformed scalar metadata can make raw append's padding-list length
    # negative. Native stitch ignores the inaccessible scalar region here.
    var malformed = jj.Noun(7)
    malformed._dimensions = [2, 0]
    check_named_stitch(malformed, seven)
    same_storage(Stitch.dyad(malformed, seven), jj.Noun(List[Int]([7])))


def check_laminate_extension() raises:
    var nine = jj.Noun(9)
    var empty = jj.Noun(List[Int]()).with_shape([0, 3])
    var extended = jj.Noun(List[Int]()).with_shape([2, 0, 3])
    named["laminate"](nine, empty, extended)
    # Itemizing a scalar would pad its row instead of extending it.
    same_storage(jj.Expr["append bind laminate", optimize=False].dyad(nine, empty),
                 jj.Noun(List[Int]([9, 0, 0, 0, 0, 0])).with_shape([2, 1, 3]))

    var huge = jj.Noun(List[Bool]()).with_shape([0, 1, Int.MAX])
    named["laminate"](jj.Noun(False), huge, jj.Noun(List[Bool]()).with_shape([2, 0, 1, Int.MAX]))
    var stale = jj.Noun(List[Int]([1, 2])).with_shape([1, 2])
    stale._dimensions = [2, 2]
    failure["laminate", Laminate](stale, nine, "shape does not match noun atom count")
    same_storage(jj.Expr[LAMINATE_BODY].dyad(stale, nine),
                 jj.Expr[LAMINATE_BODY, optimize=False].dyad(stale, nine))
    same_storage(jj.Expr[LAMINATE_BODY, optimize=False].dyad(stale, nine),
                 jj.Noun(List[Int]([1, 2, 1, 2, 9, 9, 9, 9])).with_shape([2, 2, 2]))


def check_drop_counts() raises:
    var source = jj.Noun(List[Int]([Int.MIN, 7, Int.MAX]))
    for count in [Int.MIN, -3, -1, 0, 1, 3, Int.MAX]:
        check["drop", Drop](jj.Noun(count), source)
    check["}.", Drop](jj.Noun(List[Int]([-1])), source)
    check["drop", Drop](jj.Noun(False), source)
    check["drop", Drop](jj.Noun(True), jj.Noun(List[Bool]([True, False, True])))
    assert_equal(jj.Expr["drop", optimize=False].describe(), Drop.describe())
    assert_equal(jj.Expr["}.", optimize=False].describe(), Drop.describe())

    var matrix = jj.Noun(List[Int]([0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11])).with_shape([3, 4])
    for counts in [
        jj.Noun(List[Int]([1, -1])), jj.Noun(List[Int]([-2, 1])),
        jj.Noun(List[Int]([0, 0])), jj.Noun(List[Int]([Int.MIN, Int.MAX])),
        jj.Noun(List[Bool]([False, True])),
    ]:
        check["drop", Drop](counts, matrix)
    named["drop"](jj.Noun(List[Int]([1, -1])), matrix,
                  jj.Noun(List[Int]([4, 5, 6, 8, 9, 10])).with_shape([2, 3]))

    var nan = bitcast[DType.float64](UInt64(0x7ff8000000000011))
    var floats = jj.Noun(List[Float64]([1., -0., nan, 5e-324]))
    check["drop", Drop](jj.Noun(1), floats)
    check["drop", Drop](jj.Noun(-1), floats)
    # A scalar extends along every supplied count axis; no counts keep its rank.
    for scalar in [jj.Noun(True), jj.Noun(Int.MAX), jj.Noun(nan)]:
        check["drop", Drop](jj.Noun(List[Int]()), scalar)
        check["drop", Drop](jj.Noun(List[Int]([0, 0])), scalar)
        check["drop", Drop](jj.Noun(List[Int]([Int.MIN, Int.MAX])), scalar)

    # Higher-rank controls retain native rank-1 cells, including an empty frame.
    check["drop", Drop](jj.Noun(List[Int]([1, -1])).with_shape([2, 1]), source)
    check["drop", Drop](jj.Noun(List[Int]()).with_shape([0, 1]), source)
    check["drop", Drop](jj.Noun(List[Int]()), source)
    check["drop", Drop](jj.Noun(1), jj.Noun(List[Bool]()))
    check["drop", Drop](jj.Noun(List[Int]([1, 0, -2])),
                        jj.Noun(List[Float64]()).with_shape([2, 0, 4]))
    # Every huge product keeps a zero axis, so these never allocate huge buffers.
    var huge = jj.Noun(List[Bool]()).with_shape([Int.MAX, Int.MAX, 0])
    for count in [Int.MIN, -1, 0, 1, Int.MAX]:
        check["drop", Drop](jj.Noun(count), huge)
    check["drop", Drop](jj.Noun(List[Int]([0, Int.MIN, Int.MAX])),
                        jj.Noun(List[Int]()).with_shape([0, Int.MAX, Int.MAX]))


def check_drop_control_conversion() raises:
    var source = jj.Noun(List[Int]([3, 4, 5]))
    # Normalize before the body: rounded floats, signed zero, and infinities.
    for control in [
        -0., 0., 1.0000000000000566, -1.0000000000000566,
        inf[DType.float64](), -inf[DType.float64](), Float64(Int.MIN),
    ]:
        check["drop", Drop](jj.Noun(control), source)
    check["drop", Drop](jj.Noun(List[Float64]([inf[DType.float64](), -inf[DType.float64]()])),
                        jj.Noun(List[Int]([0, 1, 2, 3])).with_shape([2, 2]))

    var nan = bitcast[DType.float64](UInt64(0x7ff8000000000011))
    var domain = "take/drop requires an integer within Int64 range"
    for control in [0.5, 1.0000000000000568, 5e-324, nan, Float64(Int.MAX), -1e20]:
        failure["drop", Drop](jj.Noun(control), source, domain)
    failure["}.", Drop](jj.Noun(0.5), source, domain)
    # Axis-count rejection precedes conversion of even a NaN control.
    failure["drop", Drop](jj.Noun(List[Float64]([nan, 0.])), source,
                          "take/drop count has too many axes")


def check_drop_malformed() raises:
    # Only small fixtures with safe metadata access reach the native checks.
    var storage = jj.Noun(1.)
    storage.int_values.append(1)
    failure["drop", Drop](jj.Noun(0), storage, "malformed Float64 noun storage")
    var shape = jj.Noun(List[Int]([0, 1, 2, 3])).with_shape([2, 2])
    shape._dimensions[1] = 3
    failure["drop", Drop](jj.Noun(0), shape, "malformed Int64 noun shape")
    shape._dimensions = [-1, 2]
    failure["drop", Drop](jj.Noun(Int.MIN), shape, NEGATIVE_AXIS_ERROR)


def check_flat_take() raises:
    comptime Native = NumpyVerb[Kind.NUMPY_TAKE]
    comptime Reference = _Verb["numpy.take", jj.Expr["numpy.take"].ast.root, False, False]
    comptime assert Reference.dyadic_definition >= 0
    comptime assert Reference.definition == -1
    comptime assert _BODIES[Reference.dyadic_definition].phrase == "right gather (ravel of left)"
    assert_equal(jj.Expr["numpy.take"].describe(), "numpy.take")
    var nan = bitcast[DType.float64](UInt64(0xfff8000000000042))
    var signaling = bitcast[DType.float64](UInt64(0x7ff0000000000017))
    var indices = jj.Noun(List[Int]([-4, -1, 0, 2])).with_shape([2, 2])
    var empty = jj.Noun(List[Int]()).with_shape([0, 2])
    for source in [
        jj.Noun(List[Float64]([-0., 1., signaling, nan])).with_shape([2, 2]),
        jj.Noun(List[Int]([Int.MIN, 5, 7, Int.MAX])),
        jj.Noun(List[Bool]([True, False, False, True])).with_shape([1, 2, 2]),
    ]:
        check["numpy.take", Native](source, indices)
        check["numpy.take", Native](source, jj.Noun(-1))
        check["numpy.take", Native](source, empty)
    for source in [jj.Noun(-0.), jj.Noun(nan), jj.Noun(signaling), jj.Noun(Int.MIN), jj.Noun(False)]:
        check["numpy.take", Native](source, jj.Noun(-1))
        check["numpy.take", Native](source, jj.Noun(List[Int]([-1, 0])).with_shape([1, 2]))
        check["numpy.take", Native](source, empty)
    for source in [
        jj.Noun(List[Float64]()).with_shape([2, 0, 3]),
        jj.Noun(List[Int]()), jj.Noun(List[Bool]()).with_shape([0, Int.MAX]),
    ]:
        check["numpy.take", Native](source, empty)
    var high = jj.Noun(0).with_shape(List[Int](length=64, fill=1))
    check["numpy.take", Native](high, high)
    # Source and index shapes need no agreement: the index shape is the result.
    named["numpy.take"](
        jj.Noun(List[Int]([10, 11, 12, 13, 14, 15])).with_shape([2, 3]),
        jj.Noun(List[Int]([-1, 0, 3, 2])).with_shape([2, 2]),
        jj.Noun(List[Int]([15, 10, 13, 12])).with_shape([2, 2]),
    )
    assert_equal(diagnostic["numpy.take", False, True](high, high), "numpy_take requires two arguments")
    assert_equal(diagnostic["numpy.take", True, True](high, high), "numpy_take requires two arguments")


def check_flat_take_failures() raises:
    comptime Native = NumpyVerb[Kind.NUMPY_TAKE]
    var source = jj.Noun(List[Int]([0, 1, 2, 3])).with_shape([2, 2])
    for indices in [
        jj.Noun(0.), jj.Noun(True), jj.Noun(List[Float64]()), jj.Noun(List[Bool]()),
    ]:
        failure["numpy.take", Native](source, indices, "numpy kernel requires an Int64 noun")
    for index in [-5, 4, Int.MIN, Int.MAX]:
        failure["numpy.take", Native](source, jj.Noun(index),
            "numpy_take index " + String(index) + " out of bounds for size 4")
    failure["numpy.take", Native](source, jj.Noun(List[Int]([0, 4])),
        "numpy_take index 4 out of bounds for size 4")
    failure["numpy.take", Native](jj.Noun(List[Bool]()), jj.Noun(0),
        "cannot do a non-empty take from an empty axis")

    var rank = jj.Noun(0)
    rank.rank = -1
    var storage = jj.Noun(0.)
    storage.float_values.append(1.)
    var foreign = jj.Noun(List[Bool]([True]))
    foreign.int_values.append(0)
    var shape = source.copy()
    _ = shape.int_values.pop()
    # Source validation precedes the index dtype, even for an empty result.
    failure["numpy.take", Native](rank, jj.Noun(False), "malformed Int64 noun rank")
    failure["numpy.take", Native](storage, jj.Noun(List[Bool]()), "malformed Float64 noun storage")
    failure["numpy.take", Native](foreign, jj.Noun(False), "malformed Bool noun storage")
    failure["numpy.take", Native](shape, jj.Noun(False), "malformed Int64 noun shape")
    failure["numpy.take", Native](source, rank, "malformed Int64 noun rank")
    failure["numpy.take", Native](source, shape, "malformed Int64 noun shape")
    var index_storage = jj.Noun(0)
    index_storage.bool_values.append(False)
    failure["numpy.take", Native](source, index_storage, "malformed Int64 noun storage")
    var vector_shape = jj.Noun(List[Int]([0]))
    vector_shape._dimensions = [1]
    failure["numpy.take", Native](source, vector_shape, "malformed Int64 noun shape")

    var deep = jj.Noun(0).with_shape(List[Int](length=65, fill=1))
    var wide = jj.Noun(List[Int]()).with_shape([0, Int.MAX // size_of[Int]() + 1])
    # Both storage checks precede the source layout; the source layout then
    # precedes the index layout and any out-of-bounds index.
    failure["numpy.take", Native](deep, jj.Noun(False), "numpy kernel requires an Int64 noun")
    failure["numpy.take", Native](deep, shape, "malformed Int64 noun shape")
    failure["numpy.take", Native](deep, jj.Noun(99), "numpy_take supports at most 64 dimensions")
    failure["numpy.take", Native](source, deep, "numpy_take supports at most 64 dimensions")
    failure["numpy.take", Native](wide, deep, "numpy_take shape byte count overflows Int")
    failure["numpy.take", Native](source, wide, "numpy_take shape byte count overflows Int")


def main() raises:
    check_maximum()
    check_addition()
    check_numpy_arithmetic["numpy.add", Kind.NUMPY_ADD]()
    check_numpy_arithmetic["numpy.subtract", Kind.NUMPY_SUBTRACT]()
    check_numpy_arithmetic["numpy.multiply", Kind.NUMPY_MULTIPLY]()
    check_numpy_arithmetic["numpy.divide", Kind.NUMPY_DIVIDE]()
    check_flat_take()
    check_flat_take_failures()
    check_drop_counts()
    check_drop_control_conversion()
    check_drop_malformed()
    check_join_shapes()
    check_stitch_fill_and_scalars()
    check_stitch_safe_counterexamples()
    check_stitch_dangerous_empty_fallbacks()
    check_laminate_extension()
    check_booleans()
    check_gate_insertion()
    check_comparisons()
    check_extrema_bits()
    check_diagnostics()
    check_aliases_and_valence()
    print("Dyadic bodies preserve native bits, agreement, diagnostics, and valence.")
