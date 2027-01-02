"""Execute original expression trees as an oracle for phrase implementations."""

from std.collections import List
from std.math import inf, nan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

import mojj as jj
from mojj._optimizer import _FoldPlan, _Syntax
from mojj._syntax import Kind
from mojj._session import Session, _Read, evaluate
from mojj.strings import _Verb


def same(actual: jj.Noun, expected: jj.Noun) raises:
    assert_equal(actual.dims(), expected.dims())
    assert_true(actual.dtype == expected.dtype)
    for i in range(actual.length()):
        var a = actual.at(i)
        var b = expected.at(i)
        if actual.is_float64():
            assert_equal(bitcast[DType.uint64](a.as_float()), bitcast[DType.uint64](b.as_float()))
        elif actual.is_int():
            assert_equal(a.as_int(), b.as_int())
        else:
            assert_equal(a.as_bool(), b.as_bool())


def compare[phrase: StringLiteral](y: jj.Noun) raises:
    assert_equal(jj.Expr[phrase].describe(), jj.Expr[phrase, optimize=False].describe())
    same(jj.Expr[phrase].monad(y), jj.Expr[phrase, optimize=False].monad(y))


def check_recursive_mode():
    comptime phrase = "double of (sum of (times reflex))"
    comptime root = jj.Expr[phrase].ast.root
    comptime Optimized = _Verb[phrase, root]
    comptime Reference = _Verb[phrase, root, False, False]
    # Inspect the child aliases used by ComposeAll and Reflex, not separately
    # constructed reference nodes. The nested optimization is absent there.
    comptime assert Optimized.B.fold.input == _FoldPlan.VALUES
    comptime assert not Reference.optimize
    comptime assert not Reference.A.optimize
    comptime assert not Reference.B.optimize
    comptime assert Reference.B.fold.input == _FoldPlan.NONE
    comptime assert not Reference.B.B.optimize
    comptime assert not Reference.B.B.A.optimize

    comptime sentence = "sum square 2.0 3.0"
    comptime original = jj.Expr[sentence].ast
    comptime lowered = _Syntax[sentence].lowered
    comptime ReferenceSum = _Verb[sentence, original.nodes[original.root].a, False, False]
    # The original sentence has two applications; lowering builds a composition.
    comptime assert original.nodes[original.nodes[original.root].b].kind == Kind.MONAD
    comptime assert lowered.nodes[lowered.nodes[lowered.root].a].kind == Kind.COMPOSE
    comptime assert ReferenceSum.ast.nodes[original.root].a == original.nodes[original.root].a

    comptime bound = "(sum square 2.0 3.0) bind plus"
    comptime BoundReference = _Verb[bound, jj.Expr[bound].ast.root, False, False]
    comptime assert not BoundReference.ValueA.optimize
    comptime assert not BoundReference.B.optimize

    comptime named = "sum square samples"
    comptime named_ast = _Syntax[named, True].ast
    comptime NamedReference = _Read[named, named_ast.root, False]
    comptime assert not NamedReference.optimize
    comptime assert NamedReference.ast.nodes[NamedReference.current.b].kind == Kind.MONAD


def check_consumers() raises:
    var values = List[Float64]([2., -3., 4.])
    var before = values.copy()
    assert_equal(jj.Expr["sum of (times reflex)", optimize=False].reduce(values), 29.)
    assert_equal(jj.Expr["sum of (times reflex)", optimize=False].reduce_owned(values.copy()), 29.)
    assert_equal(jj.Expr["double of (sum of (times reflex))", False].reduce(values), 58.)
    assert_equal(jj.Expr["times", False].apply(-5.), -5.)
    assert_equal(jj.Expr["*", False].apply(-5.), -1.)
    assert_equal(jj.Expr["square", False].apply(3.), 9.)
    var mapped = jj.Expr["minus of square", False].map(values)
    var owned = jj.Expr["minus of square", False].map_owned(values.copy())
    same(jj.Noun(mapped), jj.Noun(List[Float64]([-4., -9., -16.])))
    same(jj.Noun(mapped), jj.Noun(owned))
    same(jj.Noun(values), jj.Noun(before))
    same(jj.Noun(jj.Expr["identity", False].map_owned(values.copy())), jj.Noun(values))

    same(jj.Expr["sum square 2.0 3.0", False].value(), jj.Noun(13.))
    same(jj.Expr["sum square 2.0 3.0"].value(), jj.Expr["sum square 2.0 3.0", False].value())
    same(jj.Expr["(sum square 2.0 3.0) bind plus", False].monad(jj.Noun(1.)), jj.Noun(14.))
    same(jj.Expr["minus bind (sum square 2.0 3.0)", False].monad(jj.Noun(1.)), jj.Noun(-12.))
    same(jj.Expr["1 2 3", False].value(), jj.Noun(List[Int]([1, 2, 3])))
    same(jj.Expr["1 2 3 plus 4 5 6", False].value(), jj.Noun(List[Int]([5, 7, 9])))
    assert_equal(jj.Expr["sum square 2.0 3.0", False].describe(), jj.Expr["sum square 2.0 3.0"].describe())


def check_inputs() raises:
    var ordinary = jj.Noun(List[Float64]([2., -3., 4.]))
    compare["sum of square"](ordinary)
    compare["mean of (times reflex)"](ordinary)
    compare["double of (sum of (times reflex))"](ordinary)
    compare["sum of abs of (behead minus curtail)"](ordinary)
    compare["sum suffix"](ordinary)
    compare["numpy.sin of numpy.cos"](ordinary)
    compare["sum of square"](jj.Noun(List[Float64]()))
    compare["sum of square"](jj.Noun(2.))
    compare["sum of square"](jj.Noun(List[Float64]([1., 2., 3., 4.])).with_shape([2, 2]))
    compare["sum of (times reflex)"](jj.Noun(List[Bool]([True, False, True])))
    compare["sum of square"](jj.Noun(List[Int]([2, -3, 4])))
    compare["times"](ordinary)
    compare["times"](jj.Noun(List[Bool]([True, False])))

    var special = List[Float64]([
        0., -0., 5e-324, 1e16, -1e16, 1e308, -1e308,
        inf[DType.float64](), -inf[DType.float64](), nan[DType.float64](),
        bitcast[DType.float64](UInt64(0xfff8000000000042)),
    ])
    for a in special:
        for b in special:
            var y = jj.Noun(List[Float64]([a, b, 1.]))
            compare["sum of (times reflex)"](y)
            compare["mean of square"](y)
            compare["double of (sum of (times reflex))"](y)

    var left = jj.Noun(List[Float64]([1., 2., 3.]))
    var right = jj.Noun(List[Float64]([4., 5., 6.]))
    same(jj.Expr["sum of square of minus"].dyad(left, right),
         jj.Expr["sum of square of minus", False].dyad(left, right))
    same(jj.Expr["sum of (times reflex)"].dyad(left, right),
         jj.Expr["sum of (times reflex)", False].dyad(left, right))


def check_nan_sums() raises:
    # Two distinct payloads expose an operand swap in the unboxed loop.
    for a in [UInt64(0x7ff8000000000011), UInt64(0xfff0000000000022)]:
        for b in [UInt64(0xfff8000000000042), UInt64(0x7ff0000000000033)]:
            var left = bitcast[DType.float64](a)
            var right = bitcast[DType.float64](b)
            for y in [
                jj.Noun(List[Float64]([left, right])),
                jj.Noun(List[Float64]([right, left, 1.])),
                jj.Noun(List[Float64]([left, inf[DType.float64](), -inf[DType.float64]()])),
            ]:
                compare["sum"](y)
                compare["+/"](y)
                compare["mean"](y)
                compare["sum suffix"](y)
                compare["sum of square"](y)


def check_reflex_maps() raises:
    var values = List[Float64]([
        -0., inf[DType.float64](), bitcast[DType.float64](UInt64(0x7ff8000000000011)),
        5e-324, bitcast[DType.float64](UInt64(0xfff0000000000022)), -2.5,
    ])
    for y in [
        jj.Noun(-0.), jj.Noun(List[Float64]()), jj.Noun(values),
        jj.Noun(values).with_shape([2, 3]), jj.Noun(List[Float64]()).with_shape([2, 0]),
        jj.Noun(List[Int]([1, 2])), jj.Noun(True),
    ]:
        compare["times reflex"](y)
        compare["plus reflex"](y)
        compare["*~"](y)
        compare["+~"](y)
        compare["minus of (times reflex)"](y)
        compare["square of (plus reflex)"](y)
    var left = jj.Noun(3.)
    var right = jj.Noun(values)
    same(jj.Expr["times reflex"].dyad(left, right), jj.Expr["times reflex", False].dyad(left, right))
    same(jj.Expr["plus reflex"].dyad(left, right), jj.Expr["plus reflex", False].dyad(left, right))


def check_errors() raises:
    with assert_raises(contains="overflow in multiplication"):
        _ = jj.Expr["times reflex"].monad(jj.Noun(Int.MAX))
    with assert_raises(contains="overflow in addition"):
        _ = jj.Expr["plus reflex"].monad(jj.Noun(Int.MAX))
    with assert_raises(contains="overflow in square"):
        _ = jj.Expr["double of (sum of square)", False].monad(jj.Noun(List[Int]([Int.MAX])))
    with assert_raises(contains="overflow in multiplication"):
        _ = jj.Expr["sum of (times reflex)", False].monad(jj.Noun(List[Int]([Int.MAX])))
    with assert_raises(contains="takes one argument"):
        _ = jj.Expr["square", False].dyad(jj.Noun(1.), jj.Noun(2.))
    with assert_raises(contains="shape"):
        _ = jj.Expr["sum of square of minus", False].dyad(
            jj.Noun(List[Float64]([1., 2.])), jj.Noun(List[Float64]([3., 4., 5.])))


def compare_session[source: StringLiteral](env: Session) raises:
    same(evaluate[source](env), evaluate[source, optimize=False](env))


def session_error[source: StringLiteral, optimize: Bool](env: Session) -> String:
    try:
        _ = evaluate[source, optimize](env)
    except e:
        return String(e)
    return ""


def compare_session_error[source: StringLiteral](env: Session, expected: String) raises:
    var actual = session_error[source, True](env)
    assert_true(expected in actual)
    assert_equal(actual, session_error[source, False](env))


def check_session() raises:
    var env = Session()
    compare_session_error["sum square samples"](env, "undefined name: samples")
    compare_session_error["sum square (leftMissing minus rightMissing)"](
        env, "undefined name: leftMissing")
    # Reuse the same source after lookup failure and across runtime guard misses.
    for value in [
        jj.Noun(List[Float64]([2., -3., 4.])), jj.Noun(List[Float64]()),
        jj.Noun(2.), jj.Noun(List[Int]([2, -3, 4])),
        jj.Noun(List[Bool]([True, False, True])),
        jj.Noun(List[Float64]([1., 2., 3., 4.])).with_shape([2, 2]),
    ]:
        env.assign("samples", value.copy())
        compare_session["sum square samples"](env)
        compare_session["mean (times reflex) samples"](env)
        compare_session["sum square (samples minus samples)"](env)
        compare_session["((sum square 2. 3.) bind plus) samples"](env)
    env.assign("samples", jj.Noun(List[Float64]([
        -0., inf[DType.float64](), bitcast[DType.float64](UInt64(0x7ff8000000000011)),
        bitcast[DType.float64](UInt64(0xfff8000000000022)),
    ])))
    compare_session["sum square samples"](env)
    compare_session["mean (times reflex) samples"](env)
    env.assign("samples", jj.Noun(List[Int]([Int.MAX])))
    compare_session_error["sum square samples"](env, "overflow in square")
    compare_session_error["sum (times reflex) samples"](env, "overflow in multiplication")
    env.assign("samples", jj.Noun(List[Float64]([1., 2.])))
    env.assign("samples1", jj.Noun(List[Float64]([3., 4., 5.])))
    compare_session_error["sum square (samples minus samples1)"](env, "shape")
    env.forget("samples")
    compare_session_error["sum square samples"](env, "undefined name: samples")


def main() raises:
    check_recursive_mode()
    check_consumers()
    check_inputs()
    check_nan_sums()
    check_reflex_maps()
    check_errors()
    check_session()
    print("Reference expressions preserve source trees, recursive mode, consumers, atom bits and errors.")
