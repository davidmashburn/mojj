"""Named extrema and reverse substitutions preserve native bits and failures."""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_true
import mojj as jj
from mojj._recipes import _BODIES, _RECIPES, _definition_index
from mojj._session import Session
from mojj.strings import _Verb
from test_composed_folds import diagnostic
from test_reference_expr import compare, compare_session, compare_session_error, same

comptime MIN = "((min insert) numpy.copysign ((min insert) of (1.0 bind numpy.copysign))) of ravel"
comptime MAX = "numpy.negative of numpy.min of numpy.negative"
comptime NANMIN = "((numpy.all of numpy.isnan) gather ((numpy.min of ((numpy.isnan gather (append bind _)) rank 0)) append numpy.min)) of ravel"
comptime NANMAX = "numpy.negative of numpy.nanmin of numpy.negative"
comptime MAX0 = "numpy.negative of (numpy.min axis 0) of numpy.negative"
comptime NANMAX0 = "numpy.negative of (numpy.nanmin axis 0) of numpy.negative"
comptime MAX_LAST = "numpy.negative of (numpy.min axis _1) of numpy.negative"
comptime NANMAX_LAST = "numpy.negative of (numpy.nanmin axis _1) of numpy.negative"


def f(bits: UInt64) -> Float64:
    return bitcast[DType.float64](bits)


def matches[word: StringLiteral, body: StringLiteral]():
    comptime root = jj.Expr[word].ast.root
    comptime body_root = jj.Expr[body].ast.root
    comptime Reference = _Verb[word, root, False, False]
    comptime Rewritten = _Verb[body, body_root]
    comptime assert Reference.definition >= 0
    comptime assert _Verb[word, root].definition == -1
    comptime assert Rewritten.recipe >= 0
    comptime assert _BODIES[Reference.definition].word == _RECIPES[Rewritten.recipe].word
    comptime assert _Verb[body, body_root, False, False].recipe == -1


def check[word: StringLiteral, body: StringLiteral](y: jj.Noun) raises:
    matches[word, body]()
    var before = y.copy()
    var native = jj.Expr[word].monad(y)
    var reference = jj.Expr[word, optimize=False].monad(y)
    same(reference, native)
    same(jj.Expr[body, optimize=False].monad(y), native)
    same(jj.Expr[body].monad(y), native)
    assert_equal(jj.Expr[word].describe(), jj.Expr[word, optimize=False].describe())
    assert_equal(jj.Expr[body].describe(), jj.Expr[body, optimize=False].describe())
    if len(reference.float_values):
        reference.float_values[0] = 12345.
    same(y, before)


def check_nanmin(y: jj.Noun) raises:
    comptime ast = jj.Expr["numpy.nanmin"].ast
    comptime reference = _Verb["numpy.nanmin", ast.root, False, False].definition
    comptime assert reference >= 0 and _BODIES[reference].phrase == NANMIN
    comptime assert _definition_index(ast, ast.root, inherited_axis=True) == -1
    comptime selected = jj.Expr["numpy.nanmin axis 0"].ast
    comptime assert _definition_index(selected, selected.root) == -1
    var expected = jj.numpy_nanmin(y)
    same(jj.Expr["numpy.nanmin", optimize=False].monad(y), expected)
    same(jj.Expr["numpy.nanmin"].monad(y), expected)
    same(jj.Expr[NANMIN, optimize=False].monad(y), expected)
    same(jj.Expr[NANMIN].monad(y), expected)
    same(jj.Expr["numpy.nanmin axis 0", optimize=False].monad(y), jj.numpy_nanmin(y, 0))
    same(jj.Expr["numpy.nanmin axis _1", optimize=False].monad(y), jj.numpy_nanmin(y, -1))
    assert_equal(jj.Expr["numpy.nanmin"].describe(), jj.Expr["numpy.nanmin", optimize=False].describe())


def all_axes(y: jj.Noun) raises:
    comptime ast = jj.Expr["numpy.min"].ast
    comptime reference = _Verb["numpy.min", ast.root, False, False].definition
    comptime assert reference >= 0 and _BODIES[reference].phrase == MIN
    comptime assert _definition_index(ast, ast.root, inherited_axis=True) == -1
    comptime selected = jj.Expr["numpy.min axis 0"].ast
    comptime assert _definition_index(selected, selected.root) == -1
    same(jj.Expr["numpy.min", optimize=False].monad(y), jj.numpy_min(y))
    same(jj.Expr["numpy.min axis 0", optimize=False].monad(y), jj.numpy_min(y, 0))
    same(jj.Expr["numpy.min axis _1", optimize=False].monad(y), jj.numpy_min(y, -1))
    assert_equal(jj.Expr["numpy.min"].describe(), jj.Expr["numpy.min", optimize=False].describe())
    check_nanmin(y)
    check["numpy.max", MAX](y)
    check["numpy.nanmax", NANMAX](y)
    check["numpy.max axis 0", MAX0](y)
    check["numpy.nanmax axis 0", NANMAX0](y)
    check["numpy.max axis _1", MAX_LAST](y)
    check["numpy.nanmax axis _1", NANMAX_LAST](y)


def failed[word: StringLiteral, body: StringLiteral, dyadic: Bool = False](
    y: jj.Noun, contains: String,
) raises:
    matches[word, body]()
    var named_error = diagnostic[word, False, dyadic](y, y)
    var body_error = diagnostic[body, False, dyadic](y, y)
    assert_true(named_error != "" and contains in named_error, String(word))
    assert_true(body_error != "", String(body))
    assert_equal(diagnostic[word, True, dyadic](y, y), named_error)
    assert_equal(diagnostic[body, True, dyadic](y, y), body_error)


def pinned(y: jj.Noun, expected: jj.Noun) raises:
    same(jj.Expr["numpy.max", optimize=False].monad(y), expected)
    same(jj.Expr["numpy.nanmax", optimize=False].monad(y), expected)
    all_axes(y)


def check_bits() raises:
    var special = List[Float64]([
        0., -0., 5e-324, -5e-324, 1e308, -1e308,
        f(UInt64(0x7ff0000000000000)), f(UInt64(0xfff0000000000000)),
        f(UInt64(0x7ff8000000000042)), f(UInt64(0xfff8000000001234)),
        f(UInt64(0x7ff0000000000042)), f(UInt64(0xfff0000000001234)),
    ])
    for a in special:
        pinned(jj.Noun(a), jj.Noun(a))
        pinned(jj.Noun(List[Float64]([a])), jj.Noun(a))
        for b in special:
            all_axes(jj.Noun(List[Float64]([a, b, -0.])))
    # Native extrema have no NumPy predicate rank limit. Flatten first.
    var deep = List[Int](length=65, fill=1)
    deep[32] = 3
    all_axes(jj.Noun(List[Float64]([special[8], -0., 0.])).with_shape(deep))
    var random_bits = UInt64(0x6a09e667f3bcc909)
    for i in range(64):
        random_bits = random_bits ^ (random_bits << 13)
        random_bits = random_bits ^ (random_bits >> 7)
        random_bits = random_bits ^ (random_bits << 17)
        var a = f(random_bits)
        pinned(jj.Noun(a), jj.Noun(a))
        pinned(jj.Noun(List[Float64]([a])), jj.Noun(a))
        all_axes(jj.Noun(List[Float64]([a, -a, 0.])))
    var first = f(UInt64(0xfff0000000001234))
    var later = f(UInt64(0x7ff8000000000042))
    var quiet_first = jj.Noun(f(UInt64(0xfff8000000001234)))
    pinned(jj.Noun(List[Float64]([first, later])), quiet_first)
    same(jj.Expr["numpy.max", optimize=False].monad(jj.Noun(List[Float64]([2., first, later]))), quiet_first)
    same(jj.Expr["numpy.nanmax", optimize=False].monad(jj.Noun(List[Float64]([first, 2., later]))), jj.Noun(2.))
    for y in [jj.Noun(List[Float64]([0., -0.])), jj.Noun(List[Float64]([-0., 0.]))]:
        pinned(y, jj.Noun(0.))
    pinned(jj.Noun(List[Float64]([-0., -0.])), jj.Noun(-0.))
    for dims in [List[Int]([2, 3]), List[Int]([1, 6]), List[Int]([6, 1]), List[Int]([1, 2, 3])]:
        all_axes(jj.Noun(List[Float64]([first, 1., later, -0., 0., 2.])).with_shape(dims))


def failed_minimum[word: StringLiteral](y: jj.Noun, contains: String) raises:
    var native = diagnostic[word, True, False](y, y)
    assert_true(contains in native)
    assert_equal(diagnostic[word, False, False](y, y), native)


def failed_minima(y: jj.Noun, contains: String) raises:
    failed_minimum["numpy.min"](y, contains)
    failed_minimum["numpy.nanmin"](y, contains)


def check_empty_and_errors() raises:
    for dims in [List[Int]([0, 2]), List[Int]([0, Int.MAX, Int.MAX])]:
        var y = jj.Noun(List[Float64]()).with_shape(dims)
        check["numpy.max axis _1", MAX_LAST](y)
        check["numpy.nanmax axis _1", NANMAX_LAST](y)
        failed["numpy.max", MAX](y, "no identity")
        failed["numpy.nanmax", NANMAX](y, "no identity")
        failed_minima(y, "no identity")
        failed["numpy.max axis 0", MAX0](y, "no identity")
        failed["numpy.nanmax axis 0", NANMAX0](y, "no identity")
    var empty_last = jj.Noun(List[Float64]()).with_shape([2, 0])
    check["numpy.max axis 0", MAX0](empty_last)
    check["numpy.nanmax axis 0", NANMAX0](empty_last)
    failed["numpy.max axis _1", MAX_LAST](empty_last, "no identity")
    failed["numpy.nanmax axis _1", NANMAX_LAST](empty_last, "no identity")
    for y in [jj.Noun(True), jj.Noun(List[Bool]([False, True])), jj.Noun(2),
              jj.Noun(List[Int]([Int.MIN, 2])), jj.Noun(List[Int]()), jj.Noun(List[Bool]())]:
        failed["numpy.max", MAX](y, "Float64")
        failed["numpy.nanmax", NANMAX](y, "Float64")
        failed_minima(y, "Float64")
        failed["numpy.max axis 0", MAX0](y, "Float64")
        failed["numpy.nanmax axis _1", NANMAX_LAST](y, "Float64")
    for y in [jj.Noun(1.), jj.Noun(List[Float64]([1., 2.]))]:
        failed["numpy.max axis 2", "numpy.negative of (numpy.min axis 2) of numpy.negative"](y, "axis out of range")
        failed["numpy.nanmax axis _3", "numpy.negative of (numpy.nanmin axis _3) of numpy.negative"](y, "axis out of range")
        failed["numpy.max", MAX, True](y, "requires one argument")
        failed["numpy.nanmax", NANMAX, True](y, "requires one argument")
    var malformed = jj.Noun(List[Float64]([1., 2.]))
    malformed.rank = 3
    failed["numpy.max", MAX](malformed, "malformed")
    failed["numpy.nanmax", NANMAX](malformed, "malformed")
    failed_minima(malformed, "malformed")
    var foreign_storage = jj.Noun(1.)
    foreign_storage.int_values.append(7)
    failed["numpy.max", MAX](foreign_storage, "malformed")
    failed["numpy.nanmax", NANMAX](foreign_storage, "malformed")
    failed_minima(foreign_storage, "malformed")


def check_signed_minimum() raises:
    matches["numpy.min", MIN]()
    for y in [jj.Noun(0.), jj.Noun(-0.), jj.Noun(List[Float64]([-0., 0.])),
              jj.Noun(List[Float64]([1., 0., -0., 2.])).with_shape([2, 2])]:
        check["numpy.min", MIN](y)
    # A leading NaN loses an ordinary strict comparison. Substituting
    # native minimum here would change both the payload and the result.
    var nan = f(UInt64(0x7ff8000000000042))
    var pair = jj.Noun(List[Float64]([nan, 2.]))
    same(jj.Expr[MIN].monad(pair), jj.Noun(2.))
    same(jj.numpy_min(pair), jj.Noun(nan))
    compare[MIN](pair)
    compare[MIN](jj.Noun(List[Float64]([2., nan])))
    var malformed = jj.Noun(List[Float64]([1., 2.]))
    malformed.rank = 3
    for y in [malformed.copy(), jj.Noun(List[Float64]()), jj.Noun(List[Int]([3, -1])),
              jj.Noun(List[Bool]([True, False])), jj.Noun(1), jj.Noun(False)]:
        var error = diagnostic[MIN, False, False](y, y)
        if error:
            assert_equal(diagnostic[MIN, True, False](y, y), error)
        else:
            compare[MIN](y)


def check_session() raises:
    var env = Session()
    compare_session_error["numpy.negative (numpy.min (numpy.negative x))"](env, "undefined name: x")
    env.assign("x", jj.Noun(List[Float64]([-0., 1., -2., 3.])).with_shape([2, 2]))
    compare_session["((min insert) numpy.copysign ((min insert) of (1.0 bind numpy.copysign))) ravel x"](env)
    compare_session["numpy.max x"](env)
    compare_session["numpy.nanmax axis _1 x"](env)
    compare_session["numpy.negative (numpy.min axis 0 (numpy.negative x))"](env)
    compare_session["numpy.negative (numpy.nanmin axis _1 (numpy.negative x))"](env)
    env.assign("x", jj.Noun(List[Int]([Int.MIN, 1])))
    compare_session_error["numpy.negative (numpy.min (numpy.negative x))"](env, "require Float64")
    env.assign("x", jj.Noun(True))
    compare_session_error["numpy.negative (numpy.nanmin (numpy.negative x))"](env, "Int64 or Float64")


def main() raises:
    check_bits()
    check_empty_and_errors()
    check_signed_minimum()
    check_session()
