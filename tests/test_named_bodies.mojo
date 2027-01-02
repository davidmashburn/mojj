"""Named bodies preserve native values, atom bits, shapes, and diagnostics."""

from std.collections import List
from std.math import inf
from std.memory import bitcast
from std.testing import assert_equal, assert_true

import mojj as jj
from mojj._session import Session
from mojj._recipes import _BODIES, _RECIPES, _definition_index, _ordered_body
from mojj._syntax import Kind, parse
from mojj._verb_base import ATOM_RANK, WHOLE_NOUN_RANK
from mojj.nouns import NounDType
from mojj.strings import _Verb
from mojj.verbs import Plus
from test_arithmetic_bodies import same_storage
from test_composed_folds import diagnostic
from test_reference_expr import compare, compare_session, compare_session_error, same


def check_definitions():
    comptime for i in range(len(_RECIPES)):
        comptime entry = _RECIPES[i]
        comptime if entry.definition:
            comptime target = parse(String(entry.word))
            comptime assert _definition_index(target, target.root, entry.call) >= 0
    comptime for i in range(len(_BODIES)):
        comptime entry = _BODIES[i]
        comptime target = parse(String(entry.word))
        comptime body = parse(String(entry.phrase))
        comptime assert _definition_index(target, target.root, entry.call) == i
        comptime assert _ordered_body(body, i, entry.call)
        comptime if entry.integral_phrase:
            comptime assert (
                entry.call == Kind.MONAD or entry.word == "plus" or entry.word == "max"
                or entry.word == "numpy.add" or entry.word == "numpy.multiply"
            ), String(entry.word)
            comptime integral = parse(String(entry.integral_phrase.value()))
            comptime assert _ordered_body(integral, i, entry.call)
        comptime if entry.boolean_phrase:
            comptime assert Bool(entry.integral_phrase)
            comptime boolean = parse(String(entry.boolean_phrase.value()))
            comptime assert _ordered_body(boolean, i, entry.call)
        comptime Ref = _Verb[entry.word, target.root, False, False]
        comptime Native = _Verb[entry.word, target.root]
        comptime if entry.call == Kind.MONAD:
            comptime assert Ref.definition == i
            comptime assert Native.definition == -1
        else:
            comptime assert entry.call == Kind.DYAD
            comptime assert Ref.dyadic_definition == i
            comptime assert Native.dyadic_definition == -1
    # The middle call is nor, even though the same glyph can mean double.
    comptime fork = parse("right +: right")
    comptime nor_word = parse("nor")
    comptime nor_id = _definition_index(nor_word, nor_word.root, Kind.DYAD)
    comptime assert not _ordered_body(fork, nor_id)
    comptime assert _ordered_body(fork, nor_id + 1)
    # Closed operands can call earlier definitions. Check both sides and
    # follow nested calls so a forward reference cannot hide inside a noun.
    comptime assert _ordered_body(parse("(double 1) bind times"), nor_id)
    comptime assert _ordered_body(parse("divide bind (1 plus 1)"), nor_id)
    comptime assert not _ordered_body(parse("times bind (head 1 2)"), nor_id)
    comptime assert not _ordered_body(parse("(1 plus (head 1 2)) bind times"), nor_id)
    comptime assert not _ordered_body(parse("times bind (1 nor 0)"), nor_id)
    comptime assert _ordered_body(parse("times bind (1 nor 0)"), nor_id + 1)
    comptime all_word = jj.Expr["numpy.all"].ast
    comptime all_id = _definition_index(all_word, all_word.root)
    comptime assert all_id >= 0
    comptime assert _definition_index(all_word, all_word.root, inherited_axis=True) == -1
    comptime selected = jj.Expr["numpy.all axis 0"].ast
    comptime assert _definition_index(selected, selected.root) == -1
    comptime count = jj.Expr["numpy.count_nonzero"].ast
    comptime assert _definition_index(count, count.root) >= 0
    comptime assert _definition_index(count, count.root, inherited_axis=True) == -1
    comptime count_axis = jj.Expr["numpy.count_nonzero axis 0"].ast
    comptime assert _definition_index(count_axis, count_axis.root) == -1
    comptime softplus = jj.Expr["scipy.special.softplus"].ast
    comptime softplus_body = _definition_index(softplus, softplus.root)
    comptime assert _RECIPES[28].definition
    comptime assert _BODIES[softplus_body].phrase == _RECIPES[28].phrase
    comptime assert _ordered_body(parse(String(_RECIPES[28].phrase)), softplus_body)
    comptime cyclic = parse("numpy.logical_not of numpy.any of numpy.logical_not")
    comptime any_word = jj.Expr["numpy.any"].ast
    comptime any_id = _definition_index(any_word, any_word.root)
    comptime assert all_id < any_id
    comptime assert _definition_index(any_word, any_word.root, inherited_axis=True) == any_id
    comptime assert not _ordered_body(cyclic, all_id)
    comptime assert not _ordered_body(cyclic, any_id)


def named[word: StringLiteral, storage: Bool = False](y: jj.Noun, native: jj.Noun) raises:
    comptime ast = jj.Expr[word].ast
    comptime assert _Verb[word, ast.root, False, False].definition >= 0
    var reference = jj.Expr[word, optimize=False].monad(y)
    comptime if storage:
        same_storage(reference, native)
        same_storage(jj.Expr[word].monad(y), reference)
    else:
        same(reference, native)
        same(jj.Expr[word].monad(y), reference)
    assert_equal(jj.Expr[word].describe(), jj.Expr[word, optimize=False].describe())


def error[word: StringLiteral, dyadic: Bool = False](y: jj.Noun, contains: String) raises:
    var reference = diagnostic[word, False, dyadic](y, y)
    assert_true(contains in reference and reference != "", String(word))
    assert_equal(diagnostic[word, True, dyadic](y, y), reference, String(word))


def monad_contract[word: StringLiteral, target: StringLiteral]() raises:
    comptime ast = jj.Expr[word].ast
    comptime Reference = _Verb[word, ast.root, False, False]
    comptime Native = _Verb[word, ast.root]
    comptime assert Reference.definition >= 0
    comptime assert _BODIES[Reference.definition].phrase == target
    comptime assert Reference.dyadic_definition == -1
    assert_equal(Reference.monad_rank(), Native.monad_rank())
    assert_equal(Reference.left_rank(), Native.left_rank())
    assert_equal(Reference.right_rank(), Native.right_rank())
    for rank in [0, 1, 3, 65]:
        assert_equal(Reference.monad_cell_rank(rank), Native.monad_cell_rank(rank))
        assert_equal(Reference.left_cell_rank(rank), Native.left_cell_rank(rank))
        assert_equal(Reference.right_cell_rank(rank), Native.right_cell_rank(rank))


def alias_contract[word: StringLiteral, target: StringLiteral]() raises:
    monad_contract[word, target]()
    var unknown = jj.Noun(1)
    unknown.dtype = NounDType(99)
    error[word](unknown, "Float64")
    var bad_bool = jj.Noun(False)
    bad_bool.int_values.append(1)
    error[word](bad_bool, "Float64")
    error[word, True](jj.Noun(1.), "one argument")


def scientific_aliases(y: jj.Noun) raises:
    named["scipy.special.cbrt"](y, jj.numpy_cbrt(y))
    named["scipy.special.log1p"](y, jj.numpy_log1p(y))
    named["scipy.special.i0"](y, jj.numpy_i0(y))


def check_trapezoid_alias() raises:
    alias_contract["numpy.trapezoid", "(numpy.sum of (halve of (behead plus curtail))) rank 1"]()
    comptime area = jj.Expr["numpy.trapezoid"].ast
    comptime assert _definition_index(area, area.root, inherited_axis=True) == -1
    comptime selected = jj.Expr["numpy.trapezoid axis 0"].ast
    comptime assert _definition_index(selected, selected.root) == -1
    alias_contract["scipy.integrate.trapezoid", "numpy.trapezoid"]()
    alias_contract["scipy.integrate.trapezoid axis 0", "numpy.trapezoid"]()
    alias_contract["scipy.integrate.trapezoid axis _1", "numpy.trapezoid"]()
    var payload = bitcast[DType.float64](UInt64(0x7ff8000000001234))
    for y in [
        jj.Noun(List[Float64]([-0., 2., 4., -6., 8., 10.])).with_shape([2, 3]),
        jj.Noun(List[Float64]([-0., -0., -0., -0.])).with_shape([2, 2]),
        jj.Noun(List[Float64]([inf[DType.float64](), payload])).with_shape([2, 1]),
        jj.Noun(List[Float64]()).with_shape([0, 3]),
        jj.Noun(List[Float64]()).with_shape([2, 0]),
    ]:
        named["numpy.trapezoid"](y, jj.numpy_trapezoid(y))
        same(jj.Expr["numpy.trapezoid axis 0", optimize=False].monad(y), jj.numpy_trapezoid(y, 0))
        named["scipy.integrate.trapezoid"](y, jj.scipy_integrate_trapezoid(y))
        named["scipy.integrate.trapezoid axis 0"](y, jj.scipy_integrate_trapezoid(y, 0))
        named["scipy.integrate.trapezoid axis _1"](y, jj.scipy_integrate_trapezoid(y, -1))
        named["scipy.integrate.trapezoid axis _2"](y, jj.scipy_integrate_trapezoid(y, -2))
    for y in [
        jj.Noun(List[Float64]()),
        jj.Noun(List[Float64]()).with_shape([0, Int.MAX // 8]),
        jj.Noun(List[Float64]([1.])).with_shape(List[Int](length=64, fill=1)),
        jj.Noun(List[Float64]([1., 2., 3., 4., 5., 6.])).with_shape([1, 2, 3]),
    ]:
        named["numpy.trapezoid"](y, jj.numpy_trapezoid(y))
        named["scipy.integrate.trapezoid"](y, jj.scipy_integrate_trapezoid(y))
    error["numpy.trapezoid"](jj.Noun(1.), "axis out of range")
    error["scipy.integrate.trapezoid"](jj.Noun(1.), "axis out of range")
    error["scipy.integrate.trapezoid axis 0"](jj.Noun(1.), "axis out of range")
    error["scipy.integrate.trapezoid axis 2"](jj.Noun(List[Float64]([1., 2.])), "axis out of range")
    for invalid in [jj.Noun(1), jj.Noun(False)]:
        error["numpy.trapezoid"](invalid, "Float64")
        error["scipy.integrate.trapezoid axis 2"](invalid, "Float64")
    error["scipy.integrate.trapezoid axis 2", True](jj.Noun(1),
        "scipy_integrate_trapezoid axis 2 requires one argument")
    var rank = jj.Noun(1.)
    rank.rank = -1
    var storage = jj.Noun(1.)
    storage.float_values.append(2.)
    var shape = jj.Noun(List[Float64]([1., 2.])).with_shape([1, 2])
    shape._dimensions[1] = 3
    for malformed in [rank^, storage^, shape^]:
        # Input and layout errors precede an invalid selected axis.
        error["numpy.trapezoid"](malformed, "malformed")
        error["scipy.integrate.trapezoid axis 2"](malformed, "malformed")
    var high = jj.Noun(List[Float64]([1.])).with_shape(List[Int](length=65, fill=1))
    error["numpy.trapezoid"](high, "at most 64 dimensions")
    error["scipy.integrate.trapezoid axis 65"](high, "at most 64 dimensions")
    var large = jj.Noun(List[Float64]()).with_shape([0, Int.MAX // 8 + 1])
    error["numpy.trapezoid"](large, "numpy_trapezoid shape byte count overflows Int")
    error["scipy.integrate.trapezoid axis 2"](large,
        "numpy_trapezoid shape byte count overflows Int")


def magnitude_and_rounding(y: jj.Noun) raises:
    named["numpy.absolute", True](y, jj.numpy_absolute(y))
    named["numpy.ceil", True](y, jj.numpy_ceil(y))
    named["numpy.trunc", True](y, jj.numpy_trunc(y))


def identity_words(y: jj.Noun) raises:
    named["plus", True](y, Plus.monad(y))
    named["numpy.real", True](y, jj.numpy_real(y))
    if y.is_bool():
        error["numpy.positive"](y, "expected an Int64 or Float64 noun")
        error["numpy.conjugate"](y, "expected an Int64 or Float64 noun")
    else:
        named["numpy.positive", True](y, jj.numpy_positive(y))
        named["numpy.conjugate", True](y, jj.numpy_conjugate(y))


def selection_words(y: jj.Noun) raises:
    named["numpy.sign"](y, jj.numpy_sign(y))
    named["numpy.angle"](y, jj.numpy_angle(y))
    named["numpy.imag"](y, jj.numpy_imag(y))
    named["scipy.special.log_expit", True](y, jj.scipy_special_log_expit(y))
    named["scipy.special.softplus"](y, jj.scipy_special_softplus(y))


def classifiers(y: jj.Noun) raises:
    named["numpy.signbit", True](y, jj.numpy_signbit(y))
    named["numpy.isnan"](y, jj.numpy_isnan(y))
    named["numpy.logical_not"](y, jj.numpy_logical_not(y))
    named["numpy.isposinf"](y, jj.numpy_isposinf(y))
    named["numpy.isneginf"](y, jj.numpy_isneginf(y))
    named["numpy.isinf"](y, jj.numpy_isinf(y))
    named["numpy.isfinite"](y, jj.numpy_isfinite(y))


def classifier_errors(y: jj.Noun, contains: String) raises:
    error["numpy.signbit"](y, contains)
    error["numpy.isnan"](y, contains)
    error["numpy.logical_not"](y, contains)
    error["numpy.isposinf"](y, contains)
    error["numpy.isneginf"](y, contains)
    error["numpy.isinf"](y, contains)
    error["numpy.isfinite"](y, contains)


def float_words(y: jj.Noun) raises:
    identity_words(y)
    magnitude_and_rounding(y)
    classifiers(y)
    selection_words(y)
    named["numpy.negative", True](y, jj.numpy_negative(y))
    named["numpy.square"](y, jj.numpy_square(y))
    compare["numpy.multiply reflex"](y)
    named["numpy.reciprocal"](y, jj.numpy_reciprocal(y))
    scientific_aliases(y)
    named["numpy.mean"](y, jj.numpy_mean(y))
    named["numpy.var"](y, jj.numpy_var(y))
    named["numpy.std"](y, jj.numpy_std(y))
    named["numpy.any"](y, jj.numpy_any(y))
    named["numpy.count_nonzero"](y, jj.numpy_count_nonzero(y))
    named["numpy.all"](y, jj.numpy_all(y))
    named["scipy.special.expit"](y, jj.scipy_special_expit(y))
    named["numpy.deg2rad"](y, jj.numpy_deg2rad(y))
    named["numpy.rad2deg"](y, jj.numpy_rad2deg(y))
    if y.length() != 0:
        named["numpy.ptp"](y, jj.numpy_ptp(y))
    else:
        error["numpy.ptp"](y, "zero-size array")


def float_errors(y: jj.Noun, contains: String) raises:
    error["numpy.angle"](y, contains)
    error["numpy.reciprocal"](y, contains)
    error["scipy.special.log_expit"](y, contains)
    error["scipy.special.softplus"](y, contains)
    error["scipy.special.cbrt"](y, contains)
    error["scipy.special.log1p"](y, contains)
    error["scipy.special.i0"](y, contains)
    error["numpy.mean"](y, contains)
    error["numpy.var"](y, contains)
    error["numpy.std"](y, contains)
    error["numpy.ptp"](y, contains)
    error["scipy.special.expit"](y, contains)
    error["numpy.deg2rad"](y, contains)
    error["numpy.rad2deg"](y, contains)


def check_values() raises:
    var values = jj.Noun(List[Float64]([
        0., -0., 5e-324, -5e-324,
        bitcast[DType.float64](UInt64(0x7fefffffffffffff)),
        bitcast[DType.float64](UInt64(0xffefffffffffffff)),
        inf[DType.float64](), -inf[DType.float64](),
        bitcast[DType.float64](UInt64(0x7ff8000000000011)),
        bitcast[DType.float64](UInt64(0xfff8000000000022)),
        bitcast[DType.float64](UInt64(0x7ff0000000000033)),
        bitcast[DType.float64](UInt64(0xfff0000000000044)),
        -180., 180., -1., 1.,
    ]))
    float_words(values)
    var positive = jj.Noun(List[Bool](length=values.length(), fill=False))
    positive.bool_values[6] = True
    var negative = jj.Noun(List[Bool](length=values.length(), fill=False))
    negative.bool_values[7] = True
    var infinite = positive.copy()
    infinite.bool_values[7] = True
    named["numpy.isposinf"](values, positive)
    named["numpy.isneginf"](values, negative)
    named["numpy.isinf"](values, infinite)
    float_words(jj.Noun(-710.0))
    float_words(values.with_shape([4, 4]))
    for i in range(values.length()):
        float_words(values.at(i))
    float_words(jj.Noun(List[Float64]([-0., 0.])))
    float_words(jj.Noun(List[Float64]([0., -0.])))
    float_words(jj.Noun(List[Float64]()))
    float_words(jj.Noun(List[Float64]()).with_shape([2, 0, 3]))

    for y in [
        jj.Noun(1), jj.Noun(False),
        jj.Noun(List[Int]([Int.MIN, 0, Int.MAX])),
        jj.Noun(List[Bool]([False, True, False, False])).with_shape([2, 2]),
        jj.Noun(List[Int]()), jj.Noun(List[Bool]()).with_shape([2, 0, 3]),
    ]:
        identity_words(y)
        magnitude_and_rounding(y)
        classifiers(y)
        if y.is_int():
            named["numpy.negative", True](y, jj.numpy_negative(y))
        else:
            error["numpy.negative"](y, "expected an Int64 or Float64 noun")
        var never = jj.Noun(False)
        if not y.is_scalar():
            never = jj.Noun(List[Bool](length=y.length(), fill=False)).with_shape(y.dims())
        named["numpy.isposinf"](y, never)
        named["numpy.isneginf"](y, never)
        named["numpy.isinf"](y, never)
        named["numpy.any"](y, jj.numpy_any(y))
        named["numpy.count_nonzero"](y, jj.numpy_count_nonzero(y))
        named["numpy.all"](y, jj.numpy_all(y))
        float_errors(y, "Float64")
        named["numpy.imag"](y, jj.numpy_imag(y))
        if y.is_int():
            named["numpy.sign"](y, jj.numpy_sign(y))
        else:
            error["numpy.sign"](y, "expected an Int64 or Float64 noun")
    for v in [Int.MIN, Int.MIN + 1, -1, 0, 1, Int.MAX]:
        magnitude_and_rounding(jj.Noun(v))
        named["numpy.negative", True](jj.Noun(v), jj.numpy_negative(jj.Noun(v)))
        named["numpy.signbit", True](jj.Noun(v), jj.numpy_signbit(jj.Noun(v)))
        named["numpy.sign"](jj.Noun(v), jj.numpy_sign(jj.Noun(v)))
    # Native identity kernels and copies both clear inactive scalar slots.
    for source in [
        jj.Noun(7), jj.Noun(-0.), jj.Noun(True),
        jj.Noun(List[Int]([Int.MIN, Int.MAX])).with_shape([1, 2]),
        jj.Noun(List[Float64]([-0., 1.])).with_shape([1, 2]),
        jj.Noun(List[Bool]([False, True])).with_shape([1, 2]),
    ]:
        var y = source.copy()
        if not y.is_scalar() or not y.is_int():
            y.int_value = 91
        if not y.is_scalar() or not y.is_float64():
            y.float_value = -0.
        if not y.is_scalar() or not y.is_bool():
            y.bool_value = True
        identity_words(y)
        # Typed bodies must not evaluate unused Int.MIN or signaling NaN slots.
        if not y.is_scalar() or not y.is_int():
            y.int_value = Int.MIN
        if not y.is_scalar() or not y.is_float64():
            y.float_value = bitcast[DType.float64](UInt64(0xfff0000000000321))
        magnitude_and_rounding(y)
        named["numpy.signbit", True](y, jj.numpy_signbit(y))
        if y.is_bool():
            error["numpy.negative"](y, "expected an Int64 or Float64 noun")
        else:
            named["numpy.negative", True](y, jj.numpy_negative(y))
    for v in values.float_values:
        same(jj.Noun(jj.Expr["numpy.absolute", optimize=False].apply(v)), jj.numpy_absolute(jj.Noun(v)))
        same(jj.Noun(jj.Expr["numpy.ceil", optimize=False].apply(v)), jj.numpy_ceil(jj.Noun(v)))
        same(jj.Noun(jj.Expr["numpy.trunc", optimize=False].apply(v)), jj.numpy_trunc(jj.Noun(v)))
        same(jj.Noun(jj.Expr["numpy.negative", optimize=False].apply(v)), jj.numpy_negative(jj.Noun(v)))
        same(jj.Noun(jj.Expr["plus", optimize=False].apply(v)), jj.Noun(v))
        same(jj.Noun(jj.Expr["numpy.real", optimize=False].apply(v)), jj.Noun(v))
        same(jj.Noun(jj.Expr["numpy.positive", optimize=False].apply(v)), jj.Noun(v))
        same(jj.Noun(jj.Expr["numpy.conjugate", optimize=False].apply(v)), jj.Noun(v))
        same(jj.Noun(jj.Expr["numpy.sign", optimize=False].apply(v)), jj.numpy_sign(jj.Noun(v)))
        same(jj.Noun(jj.Expr["numpy.angle", optimize=False].apply(v)), jj.numpy_angle(jj.Noun(v)))
        same(jj.Noun(jj.Expr["numpy.imag", optimize=False].apply(v)), jj.numpy_imag(jj.Noun(v)))
        same(jj.Noun(jj.Expr["numpy.square", optimize=False].apply(v)), jj.numpy_square(jj.Noun(v)))
        same(jj.Noun(jj.Expr["numpy.reciprocal", optimize=False].apply(v)), jj.numpy_reciprocal(jj.Noun(v)))
        same(jj.Noun(jj.Expr["scipy.special.log_expit", optimize=False].apply(v)), jj.scipy_special_log_expit(jj.Noun(v)))
        same(jj.Noun(jj.Expr["scipy.special.softplus", optimize=False].apply(v)), jj.scipy_special_softplus(jj.Noun(v)))
        same(jj.Noun(jj.Expr["scipy.special.cbrt", optimize=False].apply(v)), jj.numpy_cbrt(jj.Noun(v)))
        same(jj.Noun(jj.Expr["scipy.special.log1p", optimize=False].apply(v)), jj.numpy_log1p(jj.Noun(v)))
        same(jj.Noun(jj.Expr["scipy.special.i0", optimize=False].apply(v)), jj.numpy_i0(jj.Noun(v)))


def check_typed_unary() raises:
    monad_contract["scipy.special.log_expit", "(numpy.minimum bind (negate 0.0)) minus (numpy.log1p of numpy.exp of numpy.negative of numpy.absolute)"]()
    monad_contract["numpy.negative", "negate"]()
    monad_contract["numpy.signbit", "(less bind 0.0) of (1.0 bind numpy.copysign)"]()
    monad_contract["numpy.absolute", "numpy.copysign bind 1.0"]()
    monad_contract["numpy.ceil", "negate of numpy.floor of negate"]()
    monad_contract["numpy.trunc", "(numpy.floor of numpy.absolute) numpy.copysign right"]()
    same(jj.Expr["numpy.absolute", optimize=False].monad(jj.Noun(Int.MIN)), jj.Noun(Int.MIN))
    # NumPy negation wraps Int.MIN; ordinary negate rejects the same value.
    same(jj.Expr["numpy.negative", optimize=False].monad(jj.Noun(Int.MIN)), jj.Noun(Int.MIN))
    same(jj.Expr["numpy.multiply bind _1", optimize=False].monad(jj.Noun(Int.MIN)), jj.Noun(Int.MIN))
    error["negate"](jj.Noun(Int.MIN), "Int overflow")
    error["numpy.negative"](jj.Noun(True), "expected an Int64 or Float64 noun")


def check_square() raises:
    comptime word = "numpy.square"
    comptime body = "numpy.multiply reflex"
    comptime Reference = _Verb[word, jj.Expr[word].ast.root, False, False]
    comptime Body = _Verb[body, jj.Expr[body].ast.root, False, False]
    assert_equal(Reference.monad_rank(), ATOM_RANK)
    assert_equal(Reference.left_rank(), ATOM_RANK)
    assert_equal(Reference.right_rank(), ATOM_RANK)
    assert_equal(Body.monad_rank(), WHOLE_NOUN_RANK)
    for rank in [0, 1, 3]:
        assert_equal(Reference.monad_cell_rank(rank), ATOM_RANK)
        assert_equal(Reference.left_cell_rank(rank), ATOM_RANK)
        assert_equal(Reference.right_cell_rank(rank), ATOM_RANK)

    var values = List[Int]([
        Int.MIN, -3037000500, -3037000499, 0, 1, 3037000499, 3037000500, Int.MAX,
    ])
    var expected = jj.Noun(List[Int]([
        0, -9223372036709301616, 9223372030926249001, 0, 1,
        9223372030926249001, -9223372036709301616, 1,
    ]))
    for i in range(len(values)):
        var y = jj.Noun(values[i])
        named[word](y, jj.numpy_square(y))
        same(Reference.monad(y), expected.at(i))
        same(Body.monad(y), expected.at(i))
        compare[body](y)
    for y in [jj.Noun(values.copy()), jj.Noun(values.copy()).with_shape([2, 4])]:
        named[word](y, jj.numpy_square(y))
        same(Reference.monad(y), expected.with_shape(y.dims()))
        same(Body.monad(y), expected.with_shape(y.dims()))
        compare[body](y)
    for value in [-3037000499, 3037000499]:
        named["square"](jj.Noun(value), jj.numpy_square(jj.Noun(value)))
    for value in [Int.MIN, -3037000500, 3037000500, Int.MAX]:
        error["square"](jj.Noun(value), "Int overflow in square")

    for y in [
        jj.Noun(List[Int]()), jj.Noun(List[Int]()).with_shape([2, 0, 3]),
    ]:
        named[word](y, jj.numpy_square(y))
        same(Body.monad(y), y)
        compare[body](y)
    # The named input guard rejects Bool before multiplication, even when empty.
    for y in [
        jj.Noun(False), jj.Noun(True), jj.Noun(List[Bool]([False, True])),
        jj.Noun(List[Bool]([False, True])).with_shape([1, 2]),
        jj.Noun(List[Bool]()), jj.Noun(List[Bool]()).with_shape([2, 0, 3]),
    ]:
        error[word](y, "expected an Int64 or Float64 noun")
        same(Body.monad(y), y)
        same(jj.Expr[body].monad(y), y)

    var matrix = jj.Noun(List[Int]([2, -3, 0, 4])).with_shape([2, 2])
    compare["tally atop numpy.square"](matrix)
    same(jj.Expr["tally atop numpy.square", optimize=False].monad(matrix),
         jj.Noun(List[Int]([1, 1, 1, 1])).with_shape([2, 2]))
    compare["tally atop (numpy.multiply reflex)"](matrix)
    same(jj.Expr["tally atop (numpy.multiply reflex)", optimize=False].monad(matrix), jj.Noun(2))


def check_all(y: jj.Noun) raises:
    named["numpy.all"](y, jj.numpy_all(y))
    named["numpy.any"](y, jj.numpy_any(y))
    named["numpy.count_nonzero"](y, jj.numpy_count_nonzero(y))
    same(jj.Expr["numpy.count_nonzero axis 0", optimize=False].monad(y), jj.numpy_count_nonzero(y, 0))
    same(jj.Expr["numpy.count_nonzero axis _1", optimize=False].monad(y), jj.numpy_count_nonzero(y, -1))
    # Explicit all uses the direct kernel. The all inside any inherits its axis.
    same(jj.Expr["numpy.all axis 0", optimize=False].monad(y), jj.numpy_all(y, 0))
    same(jj.Expr["numpy.all axis _1", optimize=False].monad(y), jj.numpy_all(y, -1))
    named["numpy.any axis 0"](y, jj.numpy_any(y, 0))
    named["numpy.any axis _1"](y, jj.numpy_any(y, -1))


def check_whole_statistic[word: StringLiteral]():
    comptime ast = parse(String(word))
    comptime assert _definition_index(ast, ast.root, inherited_axis=True) == -1
    comptime selected = parse(String(word) + " axis 0")
    comptime assert _definition_index(selected, selected.root) == -1


def check_axes() raises:
    monad_contract["numpy.count_nonzero", "(plus bind 0) of sum of (unequal bind 0) of ravel"]()
    monad_contract["numpy.all", "(and insert) of (unequal bind 0) of ravel"]()
    for truth in [
        jj.Noun(-0.), jj.Noun(True), jj.Noun(Int.MIN),
        jj.Noun(List[Bool]([False])), jj.Noun(List[Int]([0])),
        jj.Noun(List[Bool]()).with_shape([2, 0, 3]),
        jj.Noun(List[Float64]([-0.])),
        jj.Noun(List[Int]([0, 2, -1, 0, 0, 0])).with_shape([2, 3]),
        jj.Noun(List[Bool]([True, True, False, False])).with_shape([2, 2]),
    ]:
        check_all(truth)
    var y = jj.Noun(List[Float64]([-0., 2., 4., -6., 8., 10.])).with_shape([2, 3])
    check_whole_statistic["numpy.mean"]()
    check_whole_statistic["numpy.var"]()
    same(jj.Expr["numpy.mean axis 0", optimize=False].monad(y), jj.numpy_mean(y, 0))
    same(jj.Expr["numpy.var axis _1", optimize=False].monad(y), jj.numpy_var(y, -1))
    named["numpy.std axis 0"](y, jj.numpy_std(y, 0))
    named["numpy.std axis _1"](y, jj.numpy_std(y, -1))
    named["numpy.ptp axis 0"](y, jj.numpy_ptp(y, 0))
    named["numpy.ptp axis _1"](y, jj.numpy_ptp(y, -1))
    named["numpy.any axis 0"](y, jj.numpy_any(y, 0))
    named["numpy.any axis _1"](y, jj.numpy_any(y, -1))
    named["numpy.all"](y, jj.numpy_all(y))
    for empty in [
        jj.Noun(List[Float64]()).with_shape([0, 3]),
        jj.Noun(List[Float64]()).with_shape([2, 0]),
    ]:
        named["numpy.std axis 0"](empty, jj.numpy_std(empty, 0))
        named["numpy.std axis _1"](empty, jj.numpy_std(empty, -1))
        check_all(empty)
    var empty = jj.Noun(List[Float64]()).with_shape([0, 3])
    named["numpy.ptp axis _1"](empty, jj.numpy_ptp(empty, -1))
    error["numpy.ptp axis 0"](empty, "zero-size array")
    empty = empty.with_shape([2, 0])
    named["numpy.ptp axis 0"](empty, jj.numpy_ptp(empty, 0))
    error["numpy.ptp axis _1"](empty, "zero-size array")
    for source in [y.copy(), jj.Noun(1.)]:
        error["numpy.mean axis 2"](source, "axis out of range")
        error["numpy.var axis 2"](source, "axis out of range")
        error["numpy.std axis 2"](source, "axis out of range")
        error["numpy.ptp axis _3"](source, "axis out of range")
        error["numpy.any axis 2"](source, "axis out of range")
        error["numpy.all axis 2"](source, "axis out of range")
    error["numpy.std axis 0"](jj.Noun(1.), "axis out of range")
    error["numpy.std axis _1"](jj.Noun(1.), "axis out of range")
    named["numpy.ptp axis 0"](jj.Noun(1.), jj.numpy_ptp(jj.Noun(1.), 0))
    named["numpy.ptp axis _1"](jj.Noun(1.), jj.numpy_ptp(jj.Noun(1.), -1))
    named["numpy.any axis 0"](jj.Noun(-0.), jj.numpy_any(jj.Noun(-0.), 0))
    named["numpy.any axis _1"](jj.Noun(-0.), jj.numpy_any(jj.Noun(-0.), -1))
    for truth in [
        jj.Noun(List[Int]([0, Int.MIN, Int.MAX, 0])).with_shape([2, 2]),
        jj.Noun(List[Bool]([False, True, False, False])).with_shape([2, 2]),
    ]:
        named["numpy.any axis 0"](truth, jj.numpy_any(truth, 0))
        named["numpy.any axis _1"](truth, jj.numpy_any(truth, -1))


def check_errors() raises:
    var rank = jj.Noun(1.)
    rank.rank = -1
    var storage = jj.Noun(1.)
    storage.float_values.append(2.)
    var shape = jj.Noun(List[Float64]([1., 2.])).with_shape([1, 2])
    shape._dimensions[1] = 3
    for malformed in [rank^, storage^, shape^]:
        # Plus deliberately copies malformed storage rather than validating it.
        named["plus", True](malformed, Plus.monad(malformed))
        error["numpy.real"](malformed, "malformed")
        error["numpy.positive"](malformed, "malformed")
        error["numpy.conjugate"](malformed, "malformed")
        error["numpy.square"](malformed, "malformed")
        error["numpy.negative"](malformed, "malformed")
        error["numpy.absolute"](malformed, "malformed")
        error["numpy.ceil"](malformed, "malformed")
        error["numpy.trunc"](malformed, "malformed")
        error["numpy.multiply reflex"](malformed, "malformed")
        classifier_errors(malformed, "malformed")
        float_errors(malformed, "malformed")
        error["numpy.any"](malformed, "malformed")
        error["numpy.all"](malformed, "malformed")
        error["numpy.count_nonzero"](malformed, "malformed")
        error["numpy.all axis 2"](malformed, "malformed")
        error["numpy.count_nonzero axis 2"](malformed, "malformed")
        error["numpy.sign"](malformed, "malformed")
        error["numpy.imag"](malformed, "malformed")
    var bad_bool = jj.Noun(False)
    bad_bool.int_values.append(1)
    named["plus", True](bad_bool, Plus.monad(bad_bool))
    error["numpy.real"](bad_bool, "malformed Bool noun storage")
    error["numpy.positive"](bad_bool, "malformed Bool noun storage")
    error["numpy.conjugate"](bad_bool, "malformed Bool noun storage")
    error["numpy.square"](bad_bool, "malformed Bool noun storage")
    error["numpy.negative"](bad_bool, "malformed Bool noun storage")
    error["numpy.absolute"](bad_bool, "malformed Bool noun storage")
    error["numpy.ceil"](bad_bool, "malformed Bool noun storage")
    error["numpy.trunc"](bad_bool, "malformed Bool noun storage")
    classifier_errors(bad_bool, "malformed Bool noun storage")
    error["numpy.sign"](bad_bool, "malformed Bool noun storage")
    error["numpy.imag"](bad_bool, "malformed Bool noun storage")
    var unknown = jj.Noun(1)
    unknown.dtype = NounDType(99)
    error["plus"](unknown, "Plus monad received an unsupported noun dtype")
    error["numpy.real"](unknown, "numpy kernel requires a Bool noun")
    error["numpy.positive"](unknown, "numpy kernel requires a Bool noun")
    error["numpy.conjugate"](unknown, "numpy kernel requires a Bool noun")
    error["numpy.square"](unknown, "numpy kernel requires a Bool noun")
    error["numpy.negative"](unknown, "numpy kernel requires a Bool noun")
    error["numpy.absolute"](unknown, "numpy kernel requires a Bool noun")
    error["numpy.ceil"](unknown, "numpy kernel requires a Bool noun")
    error["numpy.trunc"](unknown, "numpy kernel requires a Bool noun")
    classifier_errors(unknown, "numpy kernel requires a Bool noun")
    var y = jj.Noun(1.)
    error["numpy.real", True](y, "one argument")
    error["numpy.positive", True](y, "one argument")
    error["numpy.conjugate", True](y, "one argument")
    error["numpy.square", True](y, "one argument")
    error["numpy.negative", True](y, "one argument")
    error["numpy.absolute", True](y, "one argument")
    error["numpy.ceil", True](y, "one argument")
    error["numpy.trunc", True](y, "one argument")
    error["numpy.signbit", True](y, "one argument")
    comptime assert jj.Expr["numpy.negative axis 0"].ast.error != ""
    comptime assert jj.Expr["numpy.signbit axis 0"].ast.error != ""
    error["numpy.reciprocal", True](y, "one argument")
    comptime assert jj.Expr["numpy.square axis 0"].ast.error != ""
    error["numpy.isnan", True](y, "one argument")
    error["numpy.logical_not", True](y, "one argument")
    error["numpy.isposinf", True](y, "one argument")
    error["numpy.isneginf", True](y, "one argument")
    error["numpy.isinf", True](y, "one argument")
    error["numpy.isfinite", True](y, "one argument")
    error["numpy.sign", True](y, "one argument")
    error["numpy.angle", True](y, "one argument")
    error["numpy.imag", True](y, "one argument")
    error["scipy.special.log_expit", True](y, "one argument")
    error["scipy.special.softplus", True](y, "one argument")
    error["numpy.std", True](y, "one argument")
    error["numpy.ptp", True](y, "one argument")
    error["numpy.any", True](y, "one argument")
    error["numpy.all", True](y, "one argument")
    error["numpy.count_nonzero", True](y, "one argument")
    error["scipy.special.expit", True](y, "one argument")
    error["numpy.deg2rad", True](y, "one argument")
    error["numpy.rad2deg", True](y, "one argument")


def check_layout_limits() raises:
    # NumPy truth and predicate kernels impose byte limits even without data.
    var dims = List[Int](length=65, fill=1)
    dims[0] = 0
    var high = jj.Noun(List[Bool]()).with_shape(dims)
    identity_words(high)
    var tall = jj.Noun(List[Float64]()).with_shape(dims)
    identity_words(tall)
    named["numpy.square"](tall, jj.numpy_square(tall))
    named["numpy.negative", True](tall, jj.numpy_negative(tall))
    named["numpy.reciprocal"](tall, jj.numpy_reciprocal(tall))
    scientific_aliases(tall)
    classifier_errors(high, "at most 64 dimensions")
    classifier_errors(tall, "at most 64 dimensions")
    error["numpy.all"](tall, "at most 64 dimensions")
    error["numpy.count_nonzero"](tall, "at most 64 dimensions")
    error["numpy.all"](high, "at most 64 dimensions")
    error["numpy.count_nonzero"](high, "at most 64 dimensions")
    var widest = jj.Noun(List[Bool]()).with_shape([0, Int.MAX])
    named["numpy.all"](widest, jj.Noun(True))
    named["numpy.count_nonzero"](widest, jj.Noun(0))
    named["numpy.any"](widest, jj.Noun(False))
    var too_wide = jj.Noun(List[Float64]()).with_shape([0, Int.MAX // 8 + 1])
    error["numpy.all"](too_wide, "numpy truth input shape byte count overflows")
    error["numpy.count_nonzero"](too_wide, "numpy truth input shape byte count overflows")
    var empty = jj.Noun(List[Float64]()).with_shape([0, Int.MAX, Int.MAX, 1])
    identity_words(empty)
    magnitude_and_rounding(empty)
    named["numpy.square"](empty, jj.numpy_square(empty))
    named["numpy.negative", True](empty, jj.numpy_negative(empty))
    named["numpy.reciprocal"](empty, jj.numpy_reciprocal(empty))
    named["numpy.std axis _1"](empty, jj.numpy_std(empty, -1))
    named["numpy.ptp axis _1"](empty, jj.numpy_ptp(empty, -1))
    selection_words(empty)
    scientific_aliases(empty)
    var ints = jj.Noun(List[Int]()).with_shape([Int.MAX, 2, 0])
    magnitude_and_rounding(ints)
    identity_words(ints)
    named["numpy.square"](ints, jj.numpy_square(ints))
    named["numpy.negative", True](ints, jj.numpy_negative(ints))
    error["numpy.signbit"](ints, "numpy predicate input shape byte count overflows")
    named["numpy.sign"](ints, jj.numpy_sign(ints))
    named["numpy.imag"](ints, jj.numpy_imag(ints))
    named["scipy.special.expit"](empty, jj.scipy_special_expit(empty))
    named["numpy.deg2rad"](empty, jj.numpy_deg2rad(empty))
    named["numpy.rad2deg"](empty, jj.numpy_rad2deg(empty))
    classifier_errors(empty, "numpy predicate input shape byte count overflows")
    error["numpy.any"](empty, "numpy truth input shape byte count overflows")
    empty.int_values.append(1)
    error["numpy.any"](empty, "malformed Float64 noun storage")
    error["numpy.all"](empty, "malformed Float64 noun storage")
    # Negative validates storage; signbit bounds the shape before storage.
    error["numpy.negative"](empty, "malformed Float64 noun storage")
    error["numpy.signbit"](empty, "numpy predicate input shape byte count overflows")
    var wide = jj.Noun(List[Bool]()).with_shape([0, Int.MAX // 8 + 1, 1])
    classifiers(wide)
    named["numpy.any axis _1"](wide, jj.numpy_any(wide, -1))
    for source in [jj.Noun(Int.MIN), jj.Noun(-0.), jj.Noun(True)]:
        var boundary = source.with_shape(List[Int](length=64, fill=1))
        named["numpy.signbit", True](boundary, jj.numpy_signbit(boundary))
        var high_rank = source.with_shape(List[Int](length=65, fill=1))
        magnitude_and_rounding(high_rank)
        error["numpy.signbit"](high_rank, "at most 64 dimensions")
        if not source.is_bool():
            named["numpy.negative", True](high_rank, jj.numpy_negative(high_rank))
    for boundary in [
        jj.Noun(List[Float64]()).with_shape([0, Int.MAX // 8]),
        jj.Noun(List[Int]()).with_shape([Int.MAX // 8, 0]),
        jj.Noun(List[Bool]()).with_shape([Int.MAX, 0]),
    ]:
        named["numpy.signbit", True](boundary, jj.numpy_signbit(boundary))
    error["numpy.signbit"](too_wide, "numpy predicate input shape byte count overflows")


def check_nested_and_session() raises:
    var env = Session()
    var y = jj.Noun(List[Float64]([-180., -0., 1., 180.])).with_shape([2, 2])
    compare["numpy.rad2deg of numpy.deg2rad"](y)
    compare["numpy.std of scipy.special.expit"](y)
    compare["numpy.ceil of numpy.trunc of numpy.absolute"](y)
    compare["numpy.signbit of numpy.negative"](y)
    compare["tally atop numpy.negative"](y)
    compare["tally atop numpy.signbit"](y)
    compare["numpy.any of numpy.ptp axis _1"](y)
    compare["numpy.diff of scipy.special.cbrt"](y)
    compare["numpy.diff of scipy.special.log1p"](y)
    compare["numpy.diff of scipy.special.i0"](y)
    for samples in [y.copy(), jj.Noun(-0.)]:
        env.assign("samples", samples.copy())
        compare_session["plus samples"](env)
        compare_session["samples plus samples"](env)
        compare_session["numpy.real samples"](env)
        compare_session["numpy.positive samples"](env)
        compare_session["numpy.conjugate samples"](env)
        compare_session["numpy.square samples"](env)
        compare_session["numpy.negative samples"](env)
        compare_session["numpy.signbit samples"](env)
        compare_session["(numpy.multiply reflex) samples"](env)
        compare_session["numpy.reciprocal samples"](env)
        compare_session["numpy.mean samples"](env)
        compare_session["numpy.var samples"](env)
        compare_session["numpy.std samples"](env)
        compare_session["numpy.ptp samples"](env)
        compare_session["numpy.isnan samples"](env)
        compare_session["numpy.logical_not samples"](env)
        compare_session["numpy.isposinf samples"](env)
        compare_session["numpy.isneginf samples"](env)
        compare_session["numpy.isinf samples"](env)
        compare_session["numpy.isfinite samples"](env)
        compare_session["numpy.any samples"](env)
        compare_session["scipy.special.expit samples"](env)
        compare_session["scipy.special.log_expit samples"](env)
        compare_session["scipy.special.softplus samples"](env)
        compare_session["scipy.special.cbrt samples"](env)
        compare_session["scipy.special.log1p samples"](env)
        compare_session["scipy.special.i0 samples"](env)
        compare_session["numpy.deg2rad samples"](env)
        compare_session["numpy.rad2deg samples"](env)
        compare_session["numpy.std scipy.special.expit samples"](env)
        compare_session["numpy.rad2deg numpy.deg2rad samples"](env)
    env.assign("samples", jj.Noun(True))
    compare_session["plus samples"](env)
    compare_session["numpy.real samples"](env)
    compare_session_error["numpy.positive samples"](env, "Int64 or Float64")
    compare_session_error["numpy.conjugate samples"](env, "Int64 or Float64")
    compare_session_error["numpy.square samples"](env, "Int64 or Float64")
    compare_session_error["numpy.negative samples"](env, "Int64 or Float64")
    compare_session["numpy.signbit samples"](env)
    compare_session_error["numpy.reciprocal samples"](env, "Float64")
    compare_session["numpy.any samples"](env)
    compare_session_error["scipy.special.expit samples"](env, "Float64")
    env.assign("samples", jj.Noun(List[Int]([Int.MIN, Int.MAX])))
    compare_session["numpy.negative samples"](env)
    compare_session["numpy.signbit samples"](env)
    compare_session["numpy.square samples"](env)
    env.assign("samples", y.copy())
    compare_session_error["numpy.std axis 2 samples"](env, "axis out of range")
    env.forget("samples")
    compare_session_error["numpy.ptp samples"](env, "undefined name: samples")
    compare_session_error["numpy.square samples"](env, "undefined name: samples")


def main() raises:
    check_definitions()
    alias_contract["scipy.special.cbrt", "numpy.cbrt"]()
    alias_contract["scipy.special.log1p", "numpy.log1p"]()
    alias_contract["scipy.special.i0", "numpy.i0"]()
    alias_contract["numpy.mean", "numpy.sum divide (tally of ravel)"]()
    alias_contract["numpy.var", "numpy.mean of square of (right minus numpy.mean)"]()
    check_trapezoid_alias()
    check_values()
    check_square()
    check_typed_unary()
    check_layout_limits()
    check_axes()
    check_errors()
    check_nested_and_session()
    print("Named bodies preserve native atom bits, axes, dtype contracts, errors, and session behavior.")
