"""Named arithmetic bodies retain native values, storage, ranks, and errors.

Raw bodies use their component arithmetic's overflow labels. Unknown public
dtype tags and negative ranks also expose native/body domain differences; do
not run the bound bodies on negative-rank nouns (see check_malformed_inputs).
"""

from std.collections import List
from std.math import inf
from std.memory import bitcast
from std.testing import assert_equal, assert_true

import mojj as jj
from mojj._verb_base import Verb
from mojj.nouns import NounDType
from mojj.predicates import GreaterEqual, LessEqual, MatchHalve
from mojj.strings import _Verb
from mojj.verbs import Divide, Doubled, Minus, Plus, Squared, Times


comptime SQUARE_BODY = "times reflex"
comptime DOUBLE_BODY = "plus reflex"
comptime INCREMENT_BODY = "plus bind 1"
comptime DECREMENT_BODY = "minus bind 1"
comptime HALVE_BODY = "divide bind (1 plus 1)"
comptime SIGN_BODY = "(unequal bind 0) minus (double of (less bind 0))"
comptime FLOAT_SIGN_BODY = "(plus bind 0.0) of (" + SIGN_BODY + ")"
comptime TIMES_BODY = "1 bind times"
comptime NEGATE_BODY = "0 bind minus"
comptime FLOAT_NEGATE_BODY = "right numpy.copysign ((0 bind minus) of (1.0 bind numpy.copysign))"
comptime DIVIDE_BODY = "1 bind divide"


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


def native_monad[word: StringLiteral, Native: Verb](y: jj.Noun) raises -> jj.Noun:
    # The named times monad multiplies by one; Times.monad supplies signum.
    comptime if word == "times":
        return Times.dyad(jj.Noun(1), y)
    return Native.monad(y)


def named[word: StringLiteral, Native: Verb](y: jj.Noun) raises:
    comptime Reference = _Verb[word, jj.Expr[word].ast.root, False, False]
    comptime assert Reference.definition >= 0
    assert_equal(Reference.monad_rank(), Native.monad_rank())
    assert_equal(Reference.left_rank(), Native.left_rank())
    assert_equal(Reference.right_rank(), Native.right_rank())
    for rank in [0, 1, 3]:
        assert_equal(Reference.monad_cell_rank(rank), Native.monad_cell_rank(rank))
        assert_equal(Reference.left_cell_rank(rank), Native.left_cell_rank(rank))
        assert_equal(Reference.right_cell_rank(rank), Native.right_cell_rank(rank))
    var native = native_monad[word, Native](y)
    same_storage(jj.Expr[word, optimize=False].monad(y), native)
    same_storage(jj.Expr[word].monad(y), native)
    assert_equal(jj.Expr[word].describe(), jj.Expr[word, optimize=False].describe())


def check[word: StringLiteral, body: StringLiteral, Native: Verb](y: jj.Noun) raises:
    named[word, Native](y)
    same_storage(jj.Expr[body, optimize=False].monad(y), native_monad[word, Native](y))


def check_all(y: jj.Noun) raises:
    check["square", SQUARE_BODY, Squared](y)
    check["double", DOUBLE_BODY, Doubled](y)
    check["increment", INCREMENT_BODY, GreaterEqual](y)
    check["decrement", DECREMENT_BODY, LessEqual](y)
    check["halve", HALVE_BODY, MatchHalve](y)
    check_negate_and_divide(y)
    check_sign_and_times(y)


def check_negate_and_divide(y: jj.Noun) raises:
    if y.is_float64():
        check["negate", FLOAT_NEGATE_BODY, Minus](y)
    else:
        check["negate", NEGATE_BODY, Minus](y)
    named["minus", Minus](y)
    named["-", Minus](y)
    check["divide", DIVIDE_BODY, Divide](y)
    named["%", Divide](y)


def check_sign_and_times(y: jj.Noun) raises:
    if y.is_float64():
        check["sign", FLOAT_SIGN_BODY, Times](y)
        check["*", FLOAT_SIGN_BODY, Times](y)
    else:
        check["sign", SIGN_BODY, Times](y)
        check["*", SIGN_BODY, Times](y)
    check["times", TIMES_BODY, Times](y)


def diagnostic[source: StringLiteral, optimize: Bool = False, dyadic: Bool = False](
    y: jj.Noun,
) -> String:
    try:
        comptime if dyadic:
            _ = jj.Expr[source, optimize=optimize].dyad(y, y)
        else:
            _ = jj.Expr[source, optimize=optimize].monad(y)
    except error:
        return String(error)
    return ""


def native_error[word: StringLiteral, Native: Verb](y: jj.Noun) -> String:
    try:
        _ = native_monad[word, Native](y)
    except error:
        return String(error)
    return ""


def failure[word: StringLiteral, body: StringLiteral, Native: Verb](
    y: jj.Noun, expected_native: String, expected_body: String,
) raises:
    assert_equal(native_error[word, Native](y), expected_native)
    assert_equal(diagnostic[word](y), expected_native)
    assert_equal(diagnostic[word, True](y), expected_native)
    assert_equal(diagnostic[body](y), expected_body)
    if expected_native == "":
        named[word, Native](y)


def check_values() raises:
    for y in [
        jj.Noun(-7), jj.Noun(0), jj.Noun(9), jj.Noun(True), jj.Noun(False),
        jj.Noun(List[Int]()), jj.Noun(List[Bool]()), jj.Noun(List[Float64]()),
        jj.Noun(List[Int]([-7, 0, 9])),
        jj.Noun(List[Bool]([True, False, False, True])),
        jj.Noun(List[Int]([2, -3, 0, 4])).with_shape([2, 2]),
        jj.Noun(List[Bool]([True, False, False, True])).with_shape([1, 2, 2]),
        jj.Noun(List[Int]([7])).with_shape([1, 1, 1]),
        jj.Noun(List[Int]()).with_shape([0, 2]),
        jj.Noun(List[Bool]()).with_shape([2, 0, 3]),
        jj.Noun(List[Float64]()).with_shape([2, 3, 0]),
        jj.Noun(List[Int]()).with_shape([0, Int.MAX, Int.MAX]),
    ]:
        check_all(y)

    # Independently pin Bool promotion, including the empty-array dtype.
    same_storage(Squared.monad(jj.Noun(True)), jj.Noun(1))
    same_storage(Doubled.monad(jj.Noun(True)), jj.Noun(2))
    same_storage(GreaterEqual.monad(jj.Noun(False)), jj.Noun(1))
    same_storage(LessEqual.monad(jj.Noun(False)), jj.Noun(-1))
    same_storage(MatchHalve.monad(jj.Noun(True)), jj.Noun(0.5))
    same_storage(Times.monad(jj.Noun(True)), jj.Noun(1))
    same_storage(Times.monad(jj.Noun(False)), jj.Noun(0))
    same_storage(Times.dyad(jj.Noun(1), jj.Noun(True)), jj.Noun(1))
    same_storage(Minus.monad(jj.Noun(True)), jj.Noun(-1))
    same_storage(Minus.monad(jj.Noun(False)), jj.Noun(0))
    same_storage(Divide.monad(jj.Noun(True)), jj.Noun(1.))
    same_storage(Divide.monad(jj.Noun(False)), jj.Noun(inf[DType.float64]()))
    same_storage(Squared.monad(jj.Noun(List[Bool]())), jj.Noun(List[Int]()))
    same_storage(Doubled.monad(jj.Noun(List[Bool]())), jj.Noun(List[Int]()))
    same_storage(GreaterEqual.monad(jj.Noun(List[Bool]())), jj.Noun(List[Int]()))
    same_storage(LessEqual.monad(jj.Noun(List[Bool]())), jj.Noun(List[Int]()))
    same_storage(MatchHalve.monad(jj.Noun(List[Bool]())), jj.Noun(List[Float64]()))
    same_storage(Times.monad(jj.Noun(List[Bool]())), jj.Noun(List[Int]()))
    same_storage(Times.dyad(jj.Noun(1), jj.Noun(List[Bool]())), jj.Noun(List[Int]()))
    same_storage(Minus.monad(jj.Noun(List[Bool]())), jj.Noun(List[Int]()))
    same_storage(Divide.monad(jj.Noun(List[Bool]())), jj.Noun(List[Float64]()))

    # Sign and multiplication by one accept both Int64 extrema without overflow.
    var extremes = jj.Noun(List[Int]([Int.MIN, -1, 0, 1, Int.MAX]))
    check_sign_and_times(extremes)
    check_sign_and_times(extremes.with_shape([1, 5]))
    check_sign_and_times(jj.Noun(Int.MIN))
    check_sign_and_times(jj.Noun(Int.MAX))
    same_storage(Times.monad(extremes), jj.Noun(List[Int]([-1, -1, 0, 1, 1])))
    same_storage(Times.dyad(jj.Noun(1), extremes), extremes)
    check["divide", DIVIDE_BODY, Divide](extremes)
    named["%", Divide](extremes)
    check["divide", DIVIDE_BODY, Divide](jj.Noun(Int.MIN))
    for y in [
        jj.Noun(Int.MIN + 1), jj.Noun(Int.MAX),
        jj.Noun(List[Int]([Int.MIN + 1, 0, Int.MAX])).with_shape([1, 3]),
    ]:
        check_negate_and_divide(y)

    # The exact square limit is floor(sqrt(Int.MAX)) on the supported Int64.
    check["square", SQUARE_BODY, Squared](jj.Noun(List[Int]([-3037000499, 3037000499])))
    check["double", DOUBLE_BODY, Doubled](jj.Noun(List[Int]([Int.MIN // 2, Int.MAX // 2])))
    check["increment", INCREMENT_BODY, GreaterEqual](jj.Noun(List[Int]([Int.MIN, Int.MAX - 1])))
    check["decrement", DECREMENT_BODY, LessEqual](jj.Noun(List[Int]([Int.MIN + 1, Int.MAX])))
    check["halve", HALVE_BODY, MatchHalve](jj.Noun(List[Int]([Int.MIN, Int.MAX])))


def scalar_paths[word: StringLiteral, Native: Verb](values: List[Float64]) raises:
    comptime Reference = _Verb[word, jj.Expr[word].ast.root, False, False]
    assert_equal(Reference.has_float64_monad(), Native.has_float64_monad())
    for value in values:
        var native = native_monad[word, Native](jj.Noun(value))
        same_storage(jj.Noun(jj.Expr[word, optimize=False].apply(value)), native)
        same_storage(jj.Noun(jj.Expr[word].apply(value)), native)
        comptime if Native.has_float64_monad():
            same_storage(jj.Noun(Reference.float64_monad(value)), native)
    var native = native_monad[word, Native](jj.Noun(values))
    same_storage(jj.Noun(jj.Expr[word, optimize=False].map(values)), native)
    same_storage(jj.Noun(jj.Expr[word, optimize=False].map_owned(values.copy())), native)
    same_storage(jj.Noun(jj.Expr[word].map(values)), native)
    same_storage(jj.Noun(jj.Expr[word].map_owned(values.copy())), native)


def check_float_bits() raises:
    var values = List[Float64]([
        0., -0., 5e-324, -5e-324,
        bitcast[DType.float64](UInt64(0x000fffffffffffff)),
        bitcast[DType.float64](UInt64(0x800fffffffffffff)),
        bitcast[DType.float64](UInt64(0x0010000000000000)),
        bitcast[DType.float64](UInt64(0x8010000000000000)),
        bitcast[DType.float64](UInt64(0x7fefffffffffffff)),
        bitcast[DType.float64](UInt64(0xffefffffffffffff)),
        inf[DType.float64](), -inf[DType.float64](),
        bitcast[DType.float64](UInt64(0x7ff8000000000011)),
        bitcast[DType.float64](UInt64(0xfff8000000000022)),
        bitcast[DType.float64](UInt64(0x7ff0000000000033)),
        bitcast[DType.float64](UInt64(0xfff0000000000044)),
        1., -1., 1e16, -1e16, 3.,
    ])
    # Twenty-one atoms exercise both the four-lane traversal and its tail.
    check_all(jj.Noun(values))
    check_all(jj.Noun(values).with_shape([3, 7]))
    for value in values:
        check_all(jj.Noun(value))
    check_all(jj.Noun(List[Float64]([-0.])))
    scalar_paths["square", Squared](values)
    scalar_paths["double", Doubled](values)
    scalar_paths["increment", GreaterEqual](values)
    scalar_paths["decrement", LessEqual](values)
    scalar_paths["halve", MatchHalve](values)
    scalar_paths["sign", Times](values)
    scalar_paths["*", Times](values)
    scalar_paths["times", Times](values)
    scalar_paths["negate", Minus](values)
    scalar_paths["minus", Minus](values)
    scalar_paths["-", Minus](values)
    scalar_paths["divide", Divide](values)
    scalar_paths["%", Divide](values)

    # Negate changes only the sign bit, including signaling-NaN payloads.
    var negated = jj.Expr["negate", optimize=False].monad(jj.Noun(values))
    for i in range(len(values)):
        assert_equal(
            bitcast[DType.uint64](negated.float_values[i]),
            bitcast[DType.uint64](values[i]) ^ UInt64(0x8000000000000000),
        )

    # Both zero signs give positive zero. All four NaNs give positive one.
    same_storage(Times.monad(jj.Noun(values)), jj.Noun(List[Float64]([
        0., 0., 1., -1., 1., -1., 1., -1., 1., -1., 1., -1.,
        1., 1., 1., 1., 1., -1., 1., -1., 1.,
    ])))
    same_storage(Times.dyad(jj.Noun(1), jj.Noun(-0.)), jj.Noun(-0.))


def check_overflow() raises:
    for y in [
        jj.Noun(Int.MIN), jj.Noun(Int.MAX),
        jj.Noun(List[Int]([0, 3037000500])).with_shape([1, 2]),
        jj.Noun(List[Int]([0, -3037000500])),
    ]:
        failure["square", SQUARE_BODY, Squared](y, "Int overflow in square", "Int overflow in multiplication")
    for y in [
        jj.Noun(Int.MIN // 2 - 1), jj.Noun(Int.MAX // 2 + 1),
        jj.Noun(List[Int]([0, Int.MAX])).with_shape([1, 2]),
    ]:
        failure["double", DOUBLE_BODY, Doubled](y, "Int overflow in double", "Int overflow in addition")
    for y in [jj.Noun(Int.MAX), jj.Noun(List[Int]([0, Int.MAX])).with_shape([1, 2])]:
        failure["increment", INCREMENT_BODY, GreaterEqual](y, "Int overflow in increment", "Int overflow in addition")
    for y in [jj.Noun(Int.MIN), jj.Noun(List[Int]([0, Int.MIN])).with_shape([1, 2])]:
        failure["decrement", DECREMENT_BODY, LessEqual](y, "Int overflow in decrement", "Int overflow in subtraction")
        failure["negate", NEGATE_BODY, Minus](y, "Int overflow in negation", "Int overflow in subtraction")
        failure["minus", NEGATE_BODY, Minus](y, "Int overflow in negation", "Int overflow in subtraction")
        failure["-", NEGATE_BODY, Minus](y, "Int overflow in negation", "Int overflow in subtraction")


def check_malformed_inputs() raises:
    # Safe stale storage is ignored by both native arithmetic and raw bodies.
    var scalar = jj.Noun(7)
    scalar._dimensions = [2]
    scalar.int_values.append(99)
    check_all(scalar)
    var vector = jj.Noun(List[Int]([2, 3]))
    vector._dimensions = [99]
    check_all(vector)

    var shape = jj.Noun(List[Int]([2, 3])).with_shape([1, 2])
    shape._dimensions = [2, 2]
    var mismatch = "shape does not match noun atom count"
    failure["square", SQUARE_BODY, Squared](shape, mismatch, mismatch)
    failure["double", DOUBLE_BODY, Doubled](shape, mismatch, mismatch)
    failure["increment", INCREMENT_BODY, GreaterEqual](shape, mismatch, mismatch)
    failure["decrement", DECREMENT_BODY, LessEqual](shape, mismatch, mismatch)
    failure["halve", HALVE_BODY, MatchHalve](shape, mismatch, mismatch)
    failure["sign", SIGN_BODY, Times](shape, mismatch, mismatch)
    failure["*", SIGN_BODY, Times](shape, mismatch, mismatch)
    failure["times", TIMES_BODY, Times](shape, mismatch, mismatch)
    failure["negate", NEGATE_BODY, Minus](shape, mismatch, mismatch)
    failure["minus", NEGATE_BODY, Minus](shape, mismatch, mismatch)
    failure["-", NEGATE_BODY, Minus](shape, mismatch, mismatch)
    failure["divide", DIVIDE_BODY, Divide](shape, mismatch, mismatch)
    failure["%", DIVIDE_BODY, Divide](shape, mismatch, mismatch)

    # Copysign validates Float64 storage more strictly than native negate.
    var float_scalar = jj.Noun(-0.)
    float_scalar.float_values.append(99.)
    failure["negate", FLOAT_NEGATE_BODY, Minus](float_scalar, "", "malformed Float64 noun storage")
    named["minus", Minus](float_scalar)
    named["-", Minus](float_scalar)
    check["divide", DIVIDE_BODY, Divide](float_scalar)
    named["%", Divide](float_scalar)
    var float_shape = jj.Noun(List[Float64]([0., -0.])).with_shape([1, 2])
    float_shape._dimensions = [2, 2]
    failure["negate", FLOAT_NEGATE_BODY, Minus](float_shape, mismatch, "malformed Float64 noun shape")

    # Bound scalar dyads can divide by zero in agreed_atom for rank=-1 and
    # two atoms. Preserve the native result without executing those raw bodies.
    var rank = jj.Noun(List[Int]([2, 3]))
    rank.rank = -1
    named["square", Squared](rank)
    named["double", Doubled](rank)
    named["increment", GreaterEqual](rank)
    named["decrement", LessEqual](rank)
    named["halve", MatchHalve](rank)
    named["sign", Times](rank)
    named["*", Times](rank)
    named["negate", Minus](rank)
    named["minus", Minus](rank)
    named["-", Minus](rank)
    named["divide", Divide](rank)
    named["%", Divide](rank)
    # Monadic times also reaches a bound scalar dyad; do not run it here.

    var unknown = jj.Noun(7)
    unknown.dtype = NounDType(99)
    failure["sign", SIGN_BODY, Times](unknown, "Times monad received an unsupported noun dtype", "exact integer access requires an Int or Bool noun")
    failure["*", SIGN_BODY, Times](unknown, "Times monad received an unsupported noun dtype", "exact integer access requires an Int or Bool noun")
    failure["times", TIMES_BODY, Times](unknown, "Times dyad received an unsupported noun dtype", "Times dyad received an unsupported noun dtype")
    failure["square", SQUARE_BODY, Squared](unknown, "Squared monad received an unsupported noun dtype", "Times dyad received an unsupported noun dtype")
    failure["double", DOUBLE_BODY, Doubled](unknown, "Doubled monad received an unsupported noun dtype", "Plus dyad received an unsupported noun dtype")
    failure["increment", INCREMENT_BODY, GreaterEqual](unknown, "exact integer access requires an Int or Bool noun", "Plus dyad received an unsupported noun dtype")
    failure["decrement", DECREMENT_BODY, LessEqual](unknown, "exact integer access requires an Int or Bool noun", "Minus dyad received an unsupported noun dtype")
    failure["halve", HALVE_BODY, MatchHalve](unknown, "", "Divide dyad received an unsupported noun dtype")
    same_storage(MatchHalve.monad(unknown), jj.Noun(0.))
    failure["negate", NEGATE_BODY, Minus](unknown, "Minus monad received an unsupported noun dtype", "Minus dyad received an unsupported noun dtype")
    failure["minus", NEGATE_BODY, Minus](unknown, "Minus monad received an unsupported noun dtype", "Minus dyad received an unsupported noun dtype")
    failure["-", NEGATE_BODY, Minus](unknown, "Minus monad received an unsupported noun dtype", "Minus dyad received an unsupported noun dtype")
    failure["divide", DIVIDE_BODY, Divide](unknown, "Divide monad received an unsupported noun dtype", "Divide dyad received an unsupported noun dtype")
    failure["%", DIVIDE_BODY, Divide](unknown, "Divide monad received an unsupported noun dtype", "Divide dyad received an unsupported noun dtype")
    unknown = jj.Noun(List[Bool]())
    unknown.dtype = NounDType(99)
    failure["increment", INCREMENT_BODY, GreaterEqual](unknown, "", "Plus dyad received an unsupported noun dtype")
    failure["decrement", DECREMENT_BODY, LessEqual](unknown, "", "Minus dyad received an unsupported noun dtype")
    failure["halve", HALVE_BODY, MatchHalve](unknown, "", "Divide dyad received an unsupported noun dtype")
    failure["negate", NEGATE_BODY, Minus](unknown, "Minus monad received an unsupported noun dtype", "Minus dyad received an unsupported noun dtype")
    failure["divide", DIVIDE_BODY, Divide](unknown, "Divide monad received an unsupported noun dtype", "Divide dyad received an unsupported noun dtype")


def alias[glyph: StringLiteral, Native: Verb](x: jj.Noun, y: jj.Noun) raises:
    named[glyph, Native](y)
    same_storage(jj.Expr[glyph, optimize=False].dyad(x, y), Native.dyad(x, y))
    same_storage(jj.Expr[glyph].dyad(x, y), Native.dyad(x, y))


def role[unary: StringLiteral, binary: StringLiteral](y: jj.Noun) raises:
    var unary_error = "'" + String(unary) + "' takes one argument"
    var binary_error = "'" + String(binary) + "' takes two arguments"
    assert_equal(diagnostic[unary, False, True](y), unary_error)
    assert_equal(diagnostic[unary, True, True](y), unary_error)
    assert_equal(diagnostic[binary](y), binary_error)
    assert_equal(diagnostic[binary, True](y), binary_error)


def check_aliases_and_valence() raises:
    var x = jj.Noun(List[Bool]([True, False, True, False])).with_shape([2, 2])
    var y = jj.Noun(List[Bool]([False, True, True, False])).with_shape([2, 2])
    alias["*", Times](x, y)
    alias["times", Times](x, y)
    alias["minus", Minus](x, y)
    alias["-", Minus](x, y)
    alias["divide", Divide](x, y)
    alias["%", Divide](x, y)
    assert_equal(diagnostic["negate", False, True](y), "'negate' takes one argument")
    assert_equal(diagnostic["negate", True, True](y), "'negate' takes one argument")
    assert_equal(diagnostic["sign", False, True](y), "'sign' takes one argument")
    assert_equal(diagnostic["sign", True, True](y), "'sign' takes one argument")
    alias["*:", Squared](x, y)
    alias["+:", Doubled](x, y)
    alias[">:", GreaterEqual](x, y)
    alias["<:", LessEqual](x, y)
    alias["-:", MatchHalve](x, y)
    alias["-:", MatchHalve](jj.Noun(List[Int]([1, 2])), jj.Noun(List[Int]([1, 2])).with_shape([1, 2]))
    role["square", "nand"](y)
    role["double", "nor"](y)
    role["increment", "greater_equal"](y)
    role["decrement", "less_equal"](y)
    role["halve", "match"](y)
    same_storage(jj.Expr["nand", optimize=False].dyad(x, y), Squared.dyad(x, y))
    same_storage(jj.Expr["nor", optimize=False].dyad(x, y), Doubled.dyad(x, y))
    same_storage(jj.Expr["greater_equal", optimize=False].dyad(x, y), GreaterEqual.dyad(x, y))
    same_storage(jj.Expr["less_equal", optimize=False].dyad(x, y), LessEqual.dyad(x, y))
    same_storage(jj.Expr["match", optimize=False].dyad(x, y), MatchHalve.dyad(x, y))


def check_nested() raises:
    for y in [
        jj.Noun(-0.), jj.Noun(True),
        jj.Noun(List[Int]([-3, 0, 2, 7])).with_shape([2, 2]),
        jj.Noun(List[Float64]([-0., 1., -2., 1e16])).with_shape([2, 2]),
        jj.Noun(List[Float64]()).with_shape([2, 0, 3]),
    ]:
        var combined = Plus.dyad(Times.monad(y), Times.dyad(jj.Noun(1), y))
        same_storage(jj.Expr["sign plus times", optimize=False].monad(y), combined)
        same_storage(jj.Expr["sign plus times"].monad(y), combined)
        var reciprocal_negate = Divide.monad(Minus.monad(y))
        same_storage(jj.Expr["divide of negate", optimize=False].monad(y), reciprocal_negate)
        same_storage(jj.Expr["divide of negate"].monad(y), reciprocal_negate)
        var half = MatchHalve.monad(y)
        var fork = Plus.dyad(Squared.monad(half), Doubled.monad(half))
        same_storage(jj.Expr["(square plus double) of halve", optimize=False].monad(y), fork)
        same_storage(jj.Expr["(square plus double) of halve"].monad(y), fork)
        var chain = LessEqual.monad(Doubled.monad(Squared.monad(MatchHalve.monad(GreaterEqual.monad(y)))))
        same_storage(jj.Expr["decrement of double of square of halve of increment", optimize=False].monad(y), chain)
        same_storage(jj.Expr["decrement of double of square of halve of increment"].monad(y), chain)


def main() raises:
    check_values()
    check_float_bits()
    check_overflow()
    check_malformed_inputs()
    check_aliases_and_valence()
    check_nested()
    print("Arithmetic bodies preserve native bits, promotion, ranks, errors, and valence.")
