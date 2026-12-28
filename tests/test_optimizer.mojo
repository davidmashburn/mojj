from std.math import inf, nan
from std.memory import bitcast
from std.sys import argv
from std.testing import assert_equal, assert_true, assert_raises

from mojj import Expr, Noun
from mojj.strings import _Verb
from mojj._optimizer import _FoldPlan, _Syntax, _fold_plan
from mojj._syntax import Kind
from mojj.numpy_arrays import numpy_add, numpy_diff, numpy_divide, numpy_multiply, numpy_subtract
from mojj._session import Session, evaluate
from mojj.array_modifiers import Dot, Prefix, Suffix
from mojj._window_product import _is_window_product, _window_vector
from mojj.arrays import ReverseRotate
from mojj.verbs import Atop, Left, Right, Times
from mojj.arrays import Drop, Curtail
from mojj.predicates import MatchHalve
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
    var pairs = Plus.dyad(Drop.monad(x), Curtail.monad(x))
    same(Expr["sum of halve of (behead plus curtail)"].monad(x), Sum.monad(MatchHalve.monad(pairs)))
    same(Expr["sum of abs of (behead minus curtail)"].monad(x), Sum.monad(MagnitudeResidue.monad(diffs)))
    same(Expr["sum of (abs of (behead plus curtail))"].monad(x), Sum.monad(MagnitudeResidue.monad(pairs)))
    same(Expr["sum of (halve of (behead minus curtail))"].monad(x), Sum.monad(MatchHalve.monad(diffs)))
    same(evaluate["sum square x"](env), Sum.monad(Squared.monad(x)))
    var half = MatchHalve.monad(x)
    var energy = Sum.monad(Squared.monad(half))
    same(evaluate["sum square halve x"](env), energy)
    same(evaluate["(sum of square) (halve x)"](env), energy)
    same(evaluate["sum (square of halve) x"](env), energy)
    var products = Times.dyad(x, x)
    same(evaluate["sum (times reflex) x"](env), Sum.monad(products))
    same(Expr["sum of (times reflex)"].monad(x), Sum.monad(products))
    same(Expr["mean of (times reflex)"].monad(x), Mean.monad(products))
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
                same(evaluate["mean square halve (x - y)"](env),
                     Mean.monad(Squared.monad(MatchHalve.monad(delta))))
                same(evaluate["sum square x - y"](env), Sum.monad(Squared.monad(delta)))
                same(evaluate["sum abs x - y"](env), Sum.monad(MagnitudeResidue.monad(delta)))


def check_intermediate_rounding() raises:
    var env = Session()
    # Take the operands from runtime so constant folding cannot hide contraction.
    var tenth = Float64("0.1" if len(argv()) else "0.2")
    var three_tenths = Float64("0.3" if len(argv()) else "0.4")
    env.assign("y", Noun(List[Float64]([0., 0.])))
    for values in [List[Float64]([tenth, three_tenths]), List[Float64]([three_tenths, tenth])]:
        env.assign("x", Noun(values.copy()))
        same(evaluate["sum square x"](env), Noun(0.1))
        same(evaluate["sum (times reflex) x"](env), Noun(0.1))
        same(evaluate["sum square x - y"](env), Noun(0.1))
    # At 2^54, a left fold loses all three units. A right fold adds them first.
    env.assign("x", Noun(List[Float64]([134217728., 1., 1., 1.])))
    same(evaluate["sum (times reflex) x"](env), Noun(18014398509481988.))
    # The first pair mean is exactly half the smallest subnormal and rounds to zero.
    env.assign("x", Noun(List[Float64]([0., 5e-324, 5e-324])))
    same(evaluate["sum 2 mean prefix x"](env), Noun(5e-324))


def check_shared_region() raises:
    comptime full = "modifier twice f is f of f\nnumpy.tanh twice twice twice twice twice twice"
    comptime F = _Verb[full, Expr[full].ast.root]
    comptime assert F.Region.supported and len(F.Region.stages) == 64
    comptime extra = "modifier twice f is f of f\nnumpy.tanh of (numpy.tanh twice twice twice twice twice twice)"
    comptime E = _Verb[extra, Expr[extra].ast.root]
    comptime assert not E.Region.supported and len(E.Region.stages) == 0
    var sample = Noun(List[Float64]([-0., 0.5, -1.]))
    same(Expr[extra].monad(sample), Expr[extra, optimize=False].monad(sample))
    # This compact source describes 32,768 stages. Only inspect the plan.
    comptime deep = "modifier twice f is f of f\nnumpy.tanh twice twice twice twice twice twice twice twice twice twice twice twice twice twice twice"
    comptime D = _Verb[deep, Expr[deep].ast.root]
    comptime assert not D.Region.supported and len(D.Region.stages) == 0


def check_vector_region() raises:
    comptime source = "numpy.diff axis 0 of (2.0 bind numpy.add)"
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
    comptime miss = "numpy.diff axis 1 of (2.0 bind numpy.add)"
    comptime assert not _Verb[miss, Expr[miss].ast.root].Region.supported
    with assert_raises(contains="axis out of range"):
        _ = Expr[miss].monad(Noun(List[Float64]()))
    comptime deep = "numpy.diff of (numpy.diff of numpy.diff)"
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
    var valid = Noun(List[Float64]([1.]))
    same(Expr["halve atop numpy.sin"].monad(malformed), Expr["halve atop numpy.sin"].monad(valid))
    same(Expr["abs atop numpy.sin"].monad(malformed), Expr["abs atop numpy.sin"].monad(valid))
    assert_true(not V.Region.accepts(malformed))
    with assert_raises(contains="malformed Float64 noun storage"):
        _ = Expr[source].monad(malformed)


def check_scalar_dyad_regions() raises:
    comptime left = "(0.0 bind numpy.divide) of ((0.0 bind numpy.multiply) of (_0.0 bind numpy.subtract))"
    comptime right = "(numpy.divide bind _0.0) of ((numpy.multiply bind _2.0) of (numpy.subtract bind 0.0))"
    comptime L = _Verb[left, Expr[left].ast.root]
    comptime R = _Verb[right, Expr[right].ast.root]
    comptime assert L.Region.supported and len(L.Region.stages) == 3
    comptime assert R.Region.supported and len(R.Region.stages) == 3
    for values in [
        List[Float64](), List[Float64]([-0., 0., 5e-324, 2., -3.]),
        List[Float64]([inf[DType.float64](), -inf[DType.float64](),
                       bitcast[DType.float64](UInt64(0xfff8000000005678))]),
    ]:
        var x = Noun(values.copy())
        same(Expr[left].monad(x), numpy_divide(Noun(0.), numpy_multiply(
            Noun(0.), numpy_subtract(Noun(-0.), x))))
        same(Expr[right].monad(x), numpy_divide(numpy_multiply(
            numpy_subtract(x, Noun(0.)), Noun(-2.)), Noun(-0.)))
    # The separately rounded product is one, even though exact 10 * Float64(0.1) exceeds one.
    var tenths = Noun(List[Float64]([0.1]))
    same(Expr["(numpy.subtract bind 1.0) of (10.0 bind numpy.multiply)"].monad(tenths),
         Noun(List[Float64]([0.])))
    comptime bad = "(numpy.multiply bind 2) of (numpy.divide bind 3.0)"
    comptime assert not _Verb[bad, Expr[bad].ast.root].Region.supported
    with assert_raises(contains="require Float64"):
        _ = Expr[bad].monad(tenths)
    with assert_raises(contains="require Float64"):
        _ = Expr[left].monad(Noun(List[Int]([2])))
    var malformed = Noun(List[Float64]([1.]))
    malformed._dimensions.append(1)
    assert_true(not R.Region.accepts(malformed))
    with assert_raises(contains="malformed Float64 noun shape"):
        _ = Expr[right].monad(malformed)


comptime Conv = Expr["((# @ [) ]\\ ]) (+/ . *) (|. @ [)"]
comptime EagerConv = Fork[
    Fork[Atop[Tally, Left], Prefix[Right], Right],
    Dot[Insert[Plus], Times], Atop[ReverseRotate, Left],
]


def check_authored_modifiers() raises:
    comptime area = "modifier betweenNeighbors f is behead f curtail\nsum of halve of plus betweenNeighbors"
    comptime journey = "modifier betweenNeighbors f is behead f curtail\nsum of abs of minus betweenNeighbors"
    comptime Area = Expr[area]
    comptime Journey = Expr[journey]
    comptime assert len(_Verb[area, Area.ast.root].adjacent_terms) == 2
    comptime assert len(_Verb[journey, Journey.ast.root].adjacent_terms) == 2
    assert_equal(Area.describe(), Expr["sum of halve of (behead plus curtail)"].describe())
    assert_equal(Journey.describe(), Expr["sum of abs of (behead minus curtail)"].describe())
    var samples = Noun(List[Float64]([1., 4., 2., 6.]))
    same(Area.monad(samples), Noun(9.5))
    same(Journey.monad(samples), Noun(9.))
    same(Expr["modifier twice f is f of f\nminus twice"].dyad(Noun(7), Noun(3)), Noun(-4))
    same(Expr["modifier twice f is f of f\nhalve twice twice"].monad(Noun(16.)), Noun(1.))


def check_window_product() raises:
    comptime assert _is_window_product(Conv.ast, Conv.ast.root)
    comptime Correlation = Expr["((# @ [) ]\\ ]) (+/ . *) ["]
    comptime OtherCell = Expr["((# @ [) ]\\ ]) (+/ . +) (|. @ [)"]
    comptime OtherWindows = Expr["((# @ [) +\\ ]) (+/ . *) (|. @ [)"]
    comptime assert _is_window_product(Correlation.ast, Correlation.ast.root)
    comptime assert not _is_window_product(OtherCell.ast, OtherCell.ast.root)
    comptime assert not _is_window_product(OtherWindows.ast, OtherWindows.ast.root)
    assert_equal(Conv.describe(), EagerConv.describe())
    var kernel = Noun(List[Float64]([1., 1., 1.]))
    var signal = Noun(List[Float64]([1e16, -1e16, 1., -0., 5e-324]))
    var asymmetric = Noun(List[Float64]([2., -3.]))
    comptime EagerCorrelation = Fork[Fork[Atop[Tally, Left], Prefix[Right], Right], Dot[Sum, Times], Left]
    same(Correlation.dyad(asymmetric, signal), EagerCorrelation.dyad(asymmetric, signal))
    same(Conv.dyad(kernel, signal), EagerConv.dyad(kernel, signal))
    same(Conv.dyad(Noun(List[Float64]([1.])), Noun(List[Float64]([-0.]))), Noun(List[Float64]([-0.])))
    # Rounding the first product before addition gives zero; an FMA retains a residue.
    var epsilon = Float64(1.) / Float64(1 << 27)
    var fma_signal = Noun(List[Float64]([1. + epsilon, -1.]))
    var fma_weights = Noun(List[Float64]([1., 1. - epsilon]))
    same(Conv.dyad(fma_weights, fma_signal), Noun(List[Float64]([0.])))
    var payloads = Noun(List[Float64]([
        bitcast[DType.float64](UInt64(0x7ff8000000000001)),
        inf[DType.float64](), bitcast[DType.float64](UInt64(0xfff8000000000002)),
    ]))
    same(Conv.dyad(kernel, payloads), EagerConv.dyad(kernel, payloads))
    var empty = Noun(List[Float64]())
    same(Conv.dyad(empty, signal), EagerConv.dyad(empty, signal))
    same(Conv.dyad(kernel, empty), EagerConv.dyad(kernel, empty))
    same(Conv.dyad(signal, kernel), EagerConv.dyad(signal, kernel))
    var scalar = Noun(2.)
    same(Conv.dyad(scalar, signal), EagerConv.dyad(scalar, signal))
    var ints = Noun(List[Int]([2, 3]))
    same(Conv.dyad(ints, signal), EagerConv.dyad(ints, signal))
    var matrix = Noun(List[Float64]([1., 2., 3., 4., 5., 6.])).with_shape([2, 3])
    assert_true(not _window_vector(matrix))
    with assert_raises(contains="contracted axes"):
        _ = Conv.dyad(ints, matrix)
    with assert_raises(contains="contracted axes"):
        _ = EagerConv.dyad(ints, matrix)
    same(Conv.dyad(kernel, matrix), EagerConv.dyad(kernel, matrix))


def check_borrowed[phrase: StringLiteral](values: List[Float64]) raises:
    var noun = Noun(values)
    var before = noun.float_values.copy()
    var expected = Expr[phrase].monad(noun).as_float()
    var borrowed = Expr[phrase].reduce(values)
    var owned = Expr[phrase].reduce_owned(before.copy())
    assert_equal(bitcast[DType.uint64](borrowed), bitcast[DType.uint64](expected))
    assert_equal(bitcast[DType.uint64](owned), bitcast[DType.uint64](expected))
    assert_equal(len(values), len(before))
    for i in range(len(values)):
        assert_equal(bitcast[DType.uint64](values[i]), bitcast[DType.uint64](before[i]))


def expect_plan[
    phrase: StringLiteral, input: Int, op: Int = Kind.RIGHT.code, mean: Bool = False,
]():
    comptime assert Expr[phrase].ast.error == ""
    comptime plan = _Verb[phrase, Expr[phrase].ast.root].fold
    comptime assert plan.input == input
    comptime if input != _FoldPlan.NONE:
        comptime assert len(plan.maps) == 1 and plan.maps[0].code == op and plan.mean == mean


def expect_half_square[source: StringLiteral, input: Int = _FoldPlan.VALUES]():
    comptime ast = _Syntax[source, True].lowered
    comptime assert ast.error == ""
    comptime plan = _fold_plan(ast, ast.nodes[ast.root].a)
    comptime assert plan.input == input and len(plan.maps) == 2
    comptime assert plan.maps[0] == Kind.MATCH_HALVE and plan.maps[1] == Kind.SQUARE


def check_fold_plans() raises:
    expect_half_square["sum square halve x"]()
    expect_half_square["(sum of square) (halve x)"]()
    expect_half_square["sum (square of halve) x"]()
    expect_half_square["mean square halve (x - y)", _FoldPlan.DIFFERENCE]()
    expect_half_square["sum square halve (reverse x)"]()
    comptime nested = "double of (sum of (times reflex))"
    comptime sentence = _Syntax["sum (times reflex) x", True].lowered
    comptime assert _fold_plan(sentence, sentence.nodes[sentence.root].a).input == _FoldPlan.VALUES
    expect_plan["sum of square", _FoldPlan.VALUES, Kind.SQUARE.code]()
    expect_plan["mean of square", _FoldPlan.VALUES, Kind.SQUARE.code, True]()
    expect_plan["mean of (times reflex)", _FoldPlan.VALUES, Kind.SQUARE.code, True]()
    expect_plan["sum of (plus reflex)", _FoldPlan.VALUES, Kind.DOUBLE.code]()
    expect_plan["sum of halve", _FoldPlan.VALUES, Kind.MATCH_HALVE.code]()
    expect_plan["+/ @: *:", _FoldPlan.VALUES, Kind.SQUARE.code]()
    expect_plan["mean of square of (identity minus mean)", _FoldPlan.CENTERED, Kind.SQUARE.code, True]()
    expect_plan["sum of (times reflex) of minus", _FoldPlan.DIFFERENCE, Kind.SQUARE.code]()
    expect_plan["sum of ((times reflex) of minus)", _FoldPlan.DIFFERENCE, Kind.SQUARE.code]()
    expect_plan["sum of times", _FoldPlan.NONE]()
    expect_plan["sum atop square", _FoldPlan.NONE]()
    expect_plan["sum of (square rank 0)", _FoldPlan.NONE]()
    expect_plan["sum of square of negate", _FoldPlan.NONE]()
    expect_plan["sum of nand", _FoldPlan.NONE]()
    expect_plan["sum of nor", _FoldPlan.NONE]()
    expect_plan["sum of match", _FoldPlan.NONE]()
    expect_plan["sum of (sign reflex)", _FoldPlan.NONE]()
    expect_plan["sum of square of (identity minus tally)", _FoldPlan.NONE]()

    expect_plan["sum of square of (halve rank 0)", _FoldPlan.NONE]()
    expect_plan["sum atop (square of halve)", _FoldPlan.NONE]()
    expect_plan["sum of square of match", _FoldPlan.NONE]()
    expect_plan["sum of square of sqrt", _FoldPlan.NONE]()
    # Five applications of f -> f of f of halve give 63 maps. The
    # reduction fits too. A 64th map leaves no room for the sum.
    comptime boundary = "modifier more f is f of f of halve\nsum of (halve more more more more more)"
    comptime full = _Verb[boundary, Expr[boundary].ast.root].fold
    comptime assert full.input == _FoldPlan.VALUES and len(full.maps) == 63
    comptime shared = "modifier twice f is f of f\nsum of (halve twice twice twice twice twice twice)"
    expect_plan[shared, _FoldPlan.NONE]()
    var data = Noun(List[Float64]([1., -2., 5.]))
    same(Expr[shared].monad(data), Expr[shared, optimize=False].monad(data))

    comptime multiple = "sqrt of mean of square of halve"
    comptime stages = _Verb[multiple, Expr[multiple].ast.root].fold
    comptime assert stages.input == _FoldPlan.VALUES and stages.mean
    comptime assert len(stages.maps) == 2 and len(stages.after) == 1
    comptime assert stages.maps[0] == Kind.MATCH_HALVE and stages.maps[1] == Kind.SQUARE

    comptime pipeline = "double of sqrt of mean of (times reflex)"
    comptime ast = Expr[pipeline].ast
    comptime plan = _Verb[pipeline, ast.root].fold
    comptime assert plan.input == _FoldPlan.VALUES and plan.mean
    comptime assert len(plan.after) == 2
    comptime assert ast.nodes[plan.after[0]].kind == Kind.SQRT
    comptime assert ast.nodes[plan.after[1]].kind == Kind.DOUBLE
    assert_equal(Expr[pipeline].reduce([3., 3.]), 6.)
    assert_equal(Expr["sum of (times reflex)"].describe(), "compose_all(insert(+), reflex(times))")
    var x = Noun(List[Float64]([2., -3.]))
    same(Expr[nested].monad(x), Noun(26.))
    same(Expr["sum of (times reflex)"].dyad(x, Noun(2.)), Noun(-2.))
    same(Expr["sum of (plus reflex)"].monad(x), Noun(-2.))
    var flags = Noun(List[Bool]([True, False, True]))
    same(Expr["sum of (times reflex)"].monad(flags), Sum.monad(Times.dyad(flags, flags)))
    with assert_raises(contains="overflow in multiplication"):
        _ = Expr["sum of (times reflex)"].monad(Noun(List[Int]([Int.MAX])))
    with assert_raises(contains="overflow in square"):
        _ = Expr["sum of square"].monad(Noun(List[Int]([Int.MAX])))


def both_reductions(values: List[Float64]) raises:
    check_borrowed["sum of square"](values)
    check_borrowed["mean of square"](values)
    check_borrowed["sum of (times reflex)"](values)
    check_borrowed["mean of (times reflex)"](values)
    var x = Noun(values)
    var products = Times.dyad(x, x)
    same(Noun(Expr["sum of (times reflex)"].reduce(values)), Sum.monad(products))
    same(Noun(Expr["mean of (times reflex)"].reduce(values)), Mean.monad(products))


def check_borrowed_reductions() raises:
    both_reductions(List[Float64]())
    var special = List[Float64]([
        -0., 0., 1., 5e-324, 1.e308, -134217727., inf[DType.float64](),
        -inf[DType.float64](), bitcast[DType.float64](UInt64(0xfff8000000005678)),
        bitcast[DType.float64](UInt64(0x7ff0000000000021)),
    ])
    for a in special:
        both_reductions(List[Float64]([a]))
        for b in special:
            for c in special:
                both_reductions(List[Float64]([a, b, c]))
    var ordinary = List[Float64]([2., -3., 4.])
    check_borrowed["mean of abs"](ordinary)
    check_borrowed["sum of divide"](ordinary)
    check_borrowed["sum"](ordinary)
    check_borrowed["mean of *:"](ordinary)
    with assert_raises():
        _ = Expr["square"].reduce(ordinary)


def main() raises:
    check_fold_plans()
    check_borrowed_reductions()
    check_authored_modifiers()
    check_window_product()
    check_shared_region()
    check_vector_region()
    check_scalar_dyad_regions()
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
    assert_equal(Expr["sum square 2.0 3.0"].describe(), "monad(insert(+), monad(square, 2.0 3.0))")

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
