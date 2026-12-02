from std.math import inf, nan
from std.memory import bitcast
from std.sys import argv
from std.testing import assert_equal, assert_true, assert_raises

from mojj import Expr, Noun
from mojj.strings import _Verb
from mojj.numpy_arrays import numpy_add, numpy_diff
from mojj._session import Session, evaluate
from mojj.array_modifiers import Prefix, Suffix
from mojj.arrays import Drop, Curtail
from mojj.real_verbs import MagnitudeResidue
from mojj.verbs import Plus, Minus, Squared, Insert, Fork, Divide, Tally


comptime Sum = Insert[Plus]
comptime Mean = Fork[Sum, Divide, Tally]


def same(actual: Noun, expected: Noun) raises:
    assert_equal(actual.dims(), expected.dims())
    assert_true(actual.dtype == expected.dtype)
    for i in range(actual.length()):
        var a = actual.at(i).as_float()
        var b = expected.at(i).as_float()
        assert_equal(bitcast[DType.uint64](a), bitcast[DType.uint64](b))


def check(x: Noun) raises:
    var env = Session()
    env.assign("x", x.copy())
    env.assign("x1", x.copy())
    same(Expr["sum suffix"].monad(x), Suffix[Sum].monad(x))
    var diffs = Minus.dyad(Drop.monad(x), Curtail.monad(x))
    same(evaluate["(behead x) - curtail x"](env), diffs)
    same(Expr["behead minus curtail"].monad(x), diffs)
    same(evaluate["sum square x"](env), Sum.monad(Squared.monad(x)))
    same(Expr["sum of abs"].monad(x), Sum.monad(MagnitudeResidue.monad(x)))
    same(evaluate["mean square x - mean x"](env), Mean.monad(Squared.monad(Minus.dyad(x, Mean.monad(x)))))
    same(evaluate["mean divide x"](env), Mean.monad(Divide.monad(x)))
    var deltas = Minus.dyad(x, x)
    same(evaluate["sum abs x - x1"](env), Sum.monad(MagnitudeResidue.monad(deltas)))
    same(evaluate["sum square x - x1"](env), Sum.monad(Squared.monad(deltas)))
    same(evaluate["sum 2 mean prefix x"](env), Sum.monad(Prefix[Mean].dyad(Noun(2), x)))


def check_exceptional_triples() raises:
    var nan1 = bitcast[DType.float64](UInt64(0x7ff8000000000001))
    var nan2 = bitcast[DType.float64](UInt64(0xfff8000000000002))
    var infinity = inf[DType.float64]()
    var values = List[Float64]([0.0, -0.0, 5e-324, nan1, nan2, 1e308, -1e308, infinity, -infinity])
    var env = Session()
    for a in values:
        for b in values:
            for c in values:
                var x = Noun(List[Float64]([a, b, c]))
                var y = Noun(List[Float64]([b, c, a]))
                check(x)
                env.assign("x", x.copy())
                env.assign("y", y.copy())
                var delta = Minus.dyad(x, y)
                same(evaluate["sum square x - y"](env), Sum.monad(Squared.monad(delta)))
                same(evaluate["sum abs x - y"](env), Sum.monad(MagnitudeResidue.monad(delta)))


def check_vector_region() raises:
    comptime source = "numpy_diff axis 0 of (2.0 bind numpy_add)"
    comptime V = _Verb[source, Expr[source].ast.root]
    comptime assert len(V.Region.stages) == 2 and V.Region.differences == 1
    comptime right = "(plus bind 2.0) of (behead minus curtail)"
    comptime R = _Verb[right, Expr[right].ast.root]
    comptime assert len(R.Region.stages) == 2 and R.Region.supported
    for values in [
        List[Float64](), List[Float64]([-0.0]),
        List[Float64]([1.e16, 1., -1.e16, 5e-324, -0., 0.]),
        List[Float64]([
            inf[DType.float64](), bitcast[DType.float64](UInt64(0x7ff8000000000001)),
            bitcast[DType.float64](UInt64(0xfff8000000000002)),
        ]),
    ]:
        var y = Noun(values.copy())
        assert_true(V.Region.accepts(y))
        same(Expr[source].monad(y), numpy_diff(numpy_add(Noun(2.), y), 0))
        same(Expr[right].monad(y), Plus.dyad(numpy_diff(y), Noun(2.)))
    comptime miss = "numpy_diff axis 1 of (2.0 bind numpy_add)"
    comptime assert not _Verb[miss, Expr[miss].ast.root].Region.supported
    with assert_raises(contains="axis out of range"):
        _ = Expr[miss].monad(Noun(List[Float64]()))
    comptime deep = "numpy_diff of (numpy_diff of numpy_diff)"
    comptime D = _Verb[deep, Expr[deep].ast.root]
    comptime assert not D.Region.supported
    var signal = Noun(List[Float64]([0., 4., 1., 6., -3.]))
    same(Expr[deep].monad(signal), numpy_diff(numpy_diff(numpy_diff(signal))))
    var matrix = Noun(List[Float64]([0., 4., 1., 6.])).with_shape([2, 2])
    assert_true(not V.Region.accepts(matrix))
    same(Expr[source].monad(matrix), numpy_diff(numpy_add(Noun(2.), matrix), 0))
    var ints = Noun(List[Int]([1, 2]))
    assert_true(not V.Region.accepts(ints))
    with assert_raises(contains="require Float64"):
        _ = Expr[source].monad(ints)
    with assert_raises(contains="dyad"):
        _ = Expr[source].dyad(Noun(1.), Noun(2.))
    var malformed = Noun(List[Float64]([1.]))
    malformed.int_values.append(7)
    assert_true(not V.Region.accepts(malformed))
    with assert_raises(contains="malformed Float64 noun storage"):
        _ = Expr[source].monad(malformed)


def check_intermediate_rounding() raises:
    var env = Session()
    # Take the operands from runtime so constant folding cannot hide contraction.
    var tenth = Float64("0.1" if len(argv()) else "0.2")
    var three_tenths = Float64("0.3" if len(argv()) else "0.4")
    env.assign("y", Noun(List[Float64]([0., 0.])))
    for values in [List[Float64]([tenth, three_tenths]), List[Float64]([three_tenths, tenth])]:
        env.assign("x", Noun(values.copy()))
        same(evaluate["sum square x"](env), Noun(0.1))
        same(evaluate["sum square x - y"](env), Noun(0.1))
    # The first pair mean is exactly half the smallest subnormal and rounds to zero.
    env.assign("x", Noun(List[Float64]([0., 5e-324, 5e-324])))
    same(evaluate["sum 2 mean prefix x"](env), Noun(5e-324))



def main() raises:
    check_vector_region()
    check(Noun(List[Float64]()))
    check(Noun(List[Float64]([-0.0])))
    check(Noun(List[Float64]([1e16, -1e16, 1.0, -0.0])))
    check(Noun(List[Float64]([5e-324, 5e-324])))
    check(Noun(List[Float64]([1e308, 1e308, -1e308])))
    check(Noun(List[Float64]([inf[DType.float64](), nan[DType.float64]()])))
    check_exceptional_triples()
    check_intermediate_rounding()
    check(Noun(List[Int]([5, 2, -3])))
    check(Noun(List[Float64]([4., 2., -1., 0.])).with_shape([2, 2]))
    check(Noun(2.0))
    same(Expr["sum square 2.0 3.0"].value(), Noun(13.0))
    assert_equal(Expr["sum square 2.0 3.0"].describe(), "monad(insert(+), monad(*:, 2.0 3.0))")

    var env = Session()
    env.assign("x", Noun(List[Float64]([1e16, -1e16, 1.])))
    env.assign("xx", Noun(List[Float64]([3., 5., 7.])))
    same(evaluate["(behead x) - curtail xx"](env), Noun(List[Float64]([-1e16 - 3., -4.])))
    same(evaluate["sum prefix x"](env), Noun(List[Float64]([1e16, 0., 0.])))
    same(evaluate["sum 3 mean prefix xx"](env), Noun(5.))
    env.assign("xx", Noun(List[Float64]([2., 3.])))
    with assert_raises(contains="shape"):
        _ = evaluate["sum square x - xx"](env)
    env.assign("x", Noun(List[Int]([Int.MAX, 1])))
    with assert_raises(contains="overflow in addition"):
        _ = evaluate["sum suffix x"](env)
    with assert_raises(contains="overflow in square"):
        _ = evaluate["sum square x"](env)
    env.assign("x", Noun(List[Int]([Int.MAX, Int.MIN])))
    with assert_raises(contains="overflow in subtraction"):
        _ = evaluate["(behead x) - curtail x"](env)
