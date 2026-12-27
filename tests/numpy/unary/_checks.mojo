from std.collections import List
from std.ffi import external_call
from std.math import expm1, isfinite, isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

import mojj as jj
from integer_unary_checks import check_int
from rounding_checks import check_copy
from mojj._session import Session, evaluate
from mojj._syntax import parse
from mojj.numpy_unary import UnaryRegistry


@no_inline
def vector(bits: List[UInt64]) -> jj.Noun:
    var data = List[Float64](capacity=len(bits))
    for pattern in bits:
        data.append(bitcast[DType.float64](pattern))
    return jj.Noun.from_owned_float64(data^)


@no_inline
def check(word: String, got: jj.Noun, want: jj.Noun, ulps: UInt64) raises:
    assert_true(got.is_float64(), word)
    assert_equal(got.dims(), want.dims(), word)
    for i in range(want.length()):
        var a = got.float_value if got.is_scalar() else got.float_values[i]
        var b = want.float_value if want.is_scalar() else want.float_values[i]
        var actual = bitcast[DType.uint64](a)
        var expected = bitcast[DType.uint64](b)
        if isnan(b):
            assert_true(isnan(a), word)
        elif b == 0 or not isfinite(b) or ulps == 0:
            assert_equal(actual, expected, word)
        else:
            # Compare magnitude bits only after checking sign and finiteness.
            assert_true(isfinite(a) and a != 0 and (a < 0) == (b < 0), word)
            assert_true(max(actual, expected) - min(actual, expected) <= ulps, word + " element " + String(i))


def check_word[word: StringLiteral, typed: def(jj.Noun) raises thin -> jj.Noun](
    inputs: jj.Noun, expected: jj.Noun, ulps: UInt64
) raises:
    assert_equal(jj.Expr[word].describe(), String(word))
    var shapes: List[List[Int]] = [[64], [8, 8]]
    for shape in shapes:
        var y = inputs.with_shape(shape)
        var want = expected.with_shape(shape)
        check(String(word), typed(y), want, ulps)
        check(String(word), jj.Expr[word].monad(y), want, ulps)
    for i in range(inputs.length()):
        var y = inputs.at(i)
        var want = expected.at(i)
        check(String(word), typed(y), want, ulps)
        check(String(word), jj.Expr[word].monad(y), want, ulps)
    var empty = vector([]).with_shape([2, 0, 3])
    check(String(word), typed(empty), empty, ulps)
    check(String(word), jj.Expr[word].monad(empty), empty, ulps)
    check(String(word), UnaryRegistry.run(UnaryRegistry.index(String(word)), inputs), expected, ulps)


def check_contract() raises:
    # A caller can link the standard and Mojj expm1 in the same binary.
    assert_equal(expm1(Float64(0.125)), jj.numpy_expm1(jj.Noun(0.125)).as_float())
    with assert_raises(contains="Float64"):
        _ = jj.numpy_exp(jj.Noun(1))
    check_int["numpy.absolute", jj.numpy_absolute](
        [Int.MIN, 9007199254740993, 3037000500, 3, 0, 2, 9007199254740993, Int.MAX]
    )
    var flags = jj.Noun(List[Bool]([True, False, True, True]))
    for y in [
        jj.Noun(False), jj.Noun(True), flags.copy(), flags.with_shape([2, 2]),
        jj.Noun(List[Bool]()).with_shape([2, 0, 3]),
    ]:
        check_copy(jj.numpy_absolute(y), y)
        check_copy(jj.Expr["numpy.absolute"].monad(y), y)
        check_copy(UnaryRegistry.run(UnaryRegistry.index("numpy.absolute"), y), y)
    flags.rank = 2
    with assert_raises(contains="malformed Bool"):
        _ = jj.numpy_absolute(flags)
    var malformed = vector([0])
    malformed.rank = 2
    with assert_raises(contains="malformed"):
        _ = jj.numpy_sin(malformed)
    with assert_raises(contains="requires one argument"):
        _ = jj.Expr["numpy.sqrt"].dyad(jj.Noun(1.), jj.Noun(1.))
    var ast = parse("numpy.exp axis 0", False)
    assert_true(ast.error != "")
    assert_equal(UnaryRegistry.index("numpy_sinx"), -1)
    with assert_raises(contains="unknown scientific unary operation"):
        _ = UnaryRegistry.run(-1, jj.Noun(0.))
    var env = Session()
    env.assign("samples", jj.Noun(0.))
    assert_equal(evaluate["numpy.exp samples"](env).as_float(), 1.)
    env.assign("samples", jj.Noun(1.))
    assert_equal(evaluate["numpy.exp samples"](env).as_float(), jj.numpy_exp(jj.Noun(1.)).as_float())
    assert_equal(jj.Expr["numpy.sqrt of numpy.absolute"].apply(-4.), 2.)


@no_inline
def check_expit_bits(actual: jj.Noun, inputs: jj.Noun) raises:
    assert_true(actual.is_float64() and actual.same_shape(inputs))
    assert_equal(actual.length(), inputs.length())
    for i in range(inputs.length()):
        var x = inputs.float_value if inputs.is_scalar() else inputs.float_values[i]
        # Independent reference to the arithmetic before the scalar recipe.
        var expected = 1.0 / (1.0 + external_call["exp", Float64](-x))
        var got = actual.float_value if actual.is_scalar() else actual.float_values[i]
        assert_equal(bitcast[DType.uint64](got), bitcast[DType.uint64](expected))


def check_expit_recipe(inputs: jj.Noun) raises:
    check_expit_bits(jj.scipy_special_expit(inputs), inputs)
    check_expit_bits(jj.Expr["scipy.special.expit"].monad(inputs), inputs)
    check_expit_bits(
        jj.Expr[
            "numpy.reciprocal of increment of numpy.exp of numpy.negative",
            optimize=False,
        ].monad(inputs),
        inputs,
    )
    check_expit_bits(
        UnaryRegistry.run(UnaryRegistry.index("scipy.special.expit"), inputs),
        inputs,
    )


def check_expit_composition() raises:
    var inputs = vector([
        0x0000000000000000, 0x8000000000000000,
        0xc086300000000000, 0x4086300000000000,
        0xfff0000000000000, 0x7ff0000000000000,
        0x7ff8000000001234, 0xfff8000000005678,
        0x7ff0000000001234, 0xfff0000000005678,
        0x0000000000000001, 0x8000000000000001,
        0x000fffffffffffff, 0x800fffffffffffff,
        0x0010000000000000, 0x8010000000000000,
        0xbff0000000000000, 0x3ff0000000000000,
        0xbfd0000000000000, 0x3fd0000000000000,
        0xc085e00000000000, 0x4085e00000000000,
        0xc086280000000000, 0x4086280000000000,
        0xffefffffffffffff, 0x7fefffffffffffff,
        0xbc9cd2b297d889bc, 0x3c9cd2b297d889bc,
        0xc042000000000000, 0x4042000000000000,
        0xc000000000000000, 0x4000000000000000,
    ])
    check_expit_recipe(inputs)
    check_expit_recipe(inputs.with_shape([4, 8]))
    for i in range(inputs.length()):
        check_expit_recipe(inputs.at(i))
    check_expit_recipe(vector([]))
    check_expit_recipe(vector([]).with_shape([2, 0, 3]))
    # The public word keeps its Float64-only contract across dispatch paths.
    for y in [
        jj.Noun(1), jj.Noun(True),
        jj.Noun(List[Int]([0, 1])), jj.Noun(List[Bool]([False, True])),
    ]:
        with assert_raises(contains="Float64"):
            _ = jj.scipy_special_expit(y)
        with assert_raises(contains="Float64"):
            _ = jj.Expr["scipy.special.expit"].monad(y)
        with assert_raises(contains="Float64"):
            _ = UnaryRegistry.run(UnaryRegistry.index("scipy.special.expit"), y)
