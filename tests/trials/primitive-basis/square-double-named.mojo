"""Probe a replacement at the named Verb implementation seam, outside the registry."""

from std.math import isinf, isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import ArrayGrad, Bindings, Expr, Noun
from mojj._optimizer import _FoldPlan, _Syntax, _mapped_reduction, _fold_plan
from mojj._syntax import Kind
from mojj._verb_base import ATOM_RANK, Verb
from mojj.arrays import ShapeReshape
from mojj.modifiers import Reflex
from mojj.nouns import NounDType
from mojj.verbs import Atop, Insert, Plus, Times


struct Named[
    Arithmetic: Verb, boolean_body: StringLiteral, spelling: StringLiteral,
    dyad_name: StringLiteral, original_overflow: StringLiteral,
    named_overflow: StringLiteral,
](Verb):
    @staticmethod
    def monad(y: Noun) raises -> Noun:
        try:
            return Reflex[Self.Arithmetic].monad(y)
        except e:
            if String(e) == Self.original_overflow:
                raise Error(Self.named_overflow)
            raise e

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        # Pass complete nouns to the body. Its predicate owns agreement,
        # admission, and the Bool result dtype when there are no pairs.
        return Expr[Self.boolean_body].dyad(x, y)

    @staticmethod
    def describe() -> String:
        return Self.spelling

    @staticmethod
    def monad_rank() -> Int:
        return ATOM_RANK

    @staticmethod
    def left_rank() -> Int:
        return ATOM_RANK

    @staticmethod
    def right_rank() -> Int:
        return ATOM_RANK

    @staticmethod
    def insert_identity(dtype: NounDType) raises -> Noun:
        raise Error(String(Self.dyad_name) + " has no empty insertion identity")

    @staticmethod
    def has_float64_monad() -> Bool:
        return Self.Arithmetic.has_float64_dyad()

    @staticmethod
    def float64_monad(value: Float64) raises -> Float64:
        return Self.Arithmetic.float64_dyad(value, value)


# Expanded spelling of pairTrue and norViaAnd from the public runner trial.
comptime PAIR_TRUE = "((complement of (identity and complement)) of and)"
comptime NOR_VIA_AND = (
    "((complement of (left and " + PAIR_TRUE + ")) and "
    "(complement of (right and " + PAIR_TRUE + ")))"
)
comptime NamedSquare = Named[
    Times, "complement of and", "*:", "nand",
    "Int overflow in multiplication", "Int overflow in square",
]
comptime NamedDouble = Named[
    Plus, NOR_VIA_AND, "+:", "nor",
    "Int overflow in addition", "Int overflow in double",
]

def same(actual: Noun, expected: Noun) raises:
    assert_equal(actual.dtype.describe(), expected.dtype.describe())
    assert_equal(actual.rank, expected.rank)
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.length(), expected.length())
    for i in range(expected.length()):
        var a = actual.at(i)
        var b = expected.at(i)
        if expected.is_float64():
            assert_equal(bitcast[DType.uint64](a.as_float()), bitcast[DType.uint64](b.as_float()))
        elif expected.is_int():
            assert_equal(a.as_int(), b.as_int())
        else:
            assert_equal(a.as_bool(), b.as_bool())


def interface[Adapter: Verb, word: StringLiteral, dyad_word: StringLiteral, glyph: StringLiteral,
              overflow: StringLiteral, no_identity: StringLiteral]() raises:
    assert_equal(Adapter.describe(), Expr[glyph].describe())
    assert_equal(Expr[word].describe(), String(word))
    assert_equal(Expr[dyad_word].describe(), String(dyad_word))
    assert_equal(Adapter.monad_rank(), ATOM_RANK)
    assert_equal(Adapter.left_rank(), ATOM_RANK)
    assert_equal(Adapter.right_rank(), ATOM_RANK)
    assert_true(Adapter.has_float64_monad())
    assert_true(not Adapter.has_float64_dyad())

    var bits = Noun(List[Int]([1, 0]))
    var empty = Noun(List[Float64]()).with_shape([2, 0])
    var empty_bits = Noun(List[Bool]()).with_shape([2, 0])
    var atom_shapes = Noun(List[Int]()).with_shape([2, 0])
    same(Atop[ShapeReshape, Adapter].monad(bits), atom_shapes)
    same(Atop[ShapeReshape, Adapter].dyad(bits, bits), atom_shapes)
    same(Adapter.monad(empty_bits), Noun(List[Int]()).with_shape([2, 0]))
    same(Adapter.dyad(Noun(3), empty), empty_bits)
    same(Adapter.dyad(empty, Noun(3)), empty_bits)
    same(Adapter.dyad(bits, empty), Expr[dyad_word].dyad(bits, empty))
    with assert_raises(contains="Boolean operation requires values of 0 or 1"):
        _ = Adapter.dyad(Noun(3), Noun(0.0))
    with assert_raises(contains="Boolean operation requires values of 0 or 1"):
        _ = Adapter.dyad(Noun(0.0), Noun(3))
    with assert_raises(contains="shape agreement failed: vector lengths 2 and 1 differ"):
        _ = Adapter.dyad(Noun(List[Int]([3, 0])), Noun(List[Int]([0])))
    # A caller can still request a rank lift that evaluates the prototype.
    with assert_raises(contains="Boolean operation requires values of 0 or 1"):
        _ = Atop[ShapeReshape, Adapter].dyad(Noun(3), Noun(List[Float64]()))
    same(Atop[ShapeReshape, Adapter].dyad(Noun(0.0), Noun(List[Float64]())),
         Noun(List[Int]()).with_shape([0, 0]))

    var nan = bitcast[DType.float64](UInt64(0x7ff0000000005678))
    var vector = Noun(List[Float64]([-0.0, 0.0, nan, -1.0, nan]))
    same(Adapter.monad(vector), Expr[word].monad(vector))
    same(Noun(Adapter.float64_monad(-0.0)), Expr[word].monad(Noun(-0.0)))
    same(Noun(Adapter.float64_monad(nan)), Expr[word].monad(Noun(nan)))
    with assert_raises(contains="Int overflow in " + overflow):
        _ = Adapter.monad(Noun(Int.MAX))
    with assert_raises(contains="Int overflow in " + overflow):
        _ = Adapter.monad(Noun(List[Int]([0, Int.MIN, 1])))

    # Distinguish a real right fold, one item (no validation), no leading
    # items (identity lookup), and two leading items of width zero.
    var fold = Noun(List[Float64]([-0.0, 1.000000000000001, 1.0]))
    same(Insert[Adapter].monad(fold), Expr[dyad_word + " insert"].monad(fold))
    same(Insert[Adapter].monad(Noun(List[Int]([3]))), Noun(3))
    same(Insert[Adapter].monad(empty), Noun(List[Bool]()))
    with assert_raises(contains=no_identity):
        _ = Insert[Adapter].monad(Noun(List[Int]()))
    with assert_raises(contains=no_identity):
        _ = Insert[Adapter].monad(Noun(List[Int]()).with_shape([0, 0]))


def nor_dependency() raises:
    # Test truth values outside exact Bool storage, as well as rejection.
    var near_one = Noun(1.000000000000001)
    var neg_zero = Noun(-0.0)
    for left in [1.000000000000001, -0.0]:
        for right in [1.000000000000001, -0.0]:
            same(NamedDouble.dyad(Noun(left), Noun(right)),
                 Expr["nor"].dyad(Noun(left), Noun(right)))
    var nan = Noun(bitcast[DType.float64](UInt64(0x7ff8000000001234)))
    with assert_raises(contains="Boolean operation requires values of 0 or 1"):
        _ = NamedDouble.dyad(nan, Noun(True))
    # Floating complement of an admitted near-1.0 input is a nonzero
    # residual. Its numerical value is outside the predicate's domain.
    with assert_raises(contains="Boolean operation requires values of 0 or 1"):
        _ = Expr["and bind complement"].dyad(near_one, neg_zero)
    # Normalizing full arguments with AND reflex fixes that case, but
    # rejects a scalar the native dyad never pairs with an atom.
    comptime normalized = "and bind (complement of (and reflex))"
    same(Expr[normalized].dyad(near_one, neg_zero), Expr["nor"].dyad(near_one, neg_zero))
    with assert_raises(contains="Boolean operation requires values of 0 or 1"):
        _ = Expr[normalized].dyad(Noun(3), Noun(List[Float64]()))
    same(NamedDouble.dyad(Noun(3), Noun(List[Float64]())), Noun(List[Bool]()))


def syntax_and_rules() raises:
    comptime square = _Syntax["square", False].ast
    comptime double = _Syntax["+:", False].ast
    comptime assert square.nodes[square.root].kind == Kind.SQUARE
    comptime assert double.nodes[double.root].kind == Kind.DOUBLE
    comptime named_sum = _Syntax["sum of square", False].lowered
    comptime expanded_sum = _Syntax["sum of (times reflex)", False].lowered
    comptime assert _mapped_reduction(named_sum, named_sum.root)
    comptime assert not _mapped_reduction(expanded_sum, expanded_sum.root)
    comptime assert _fold_plan(named_sum, named_sum.root).input == _FoldPlan.VALUES
    comptime assert _fold_plan(expanded_sum, expanded_sum.root).input == _FoldPlan.VALUES
    var input = Noun(List[Float64]([1.0e-160, 1.000000000000001, -0.0]))
    same(Expr["sum of square"].monad(input), Expr["sum"].monad(NamedSquare.monad(input)))

    assert_equal(Expr["square derivative"].describe(), "scalar_derivative(2&*)")
    assert_equal(Expr["double derivative"].describe(), "scalar_derivative(2)")
    assert_true(Expr["square derivative"].describe() != Expr["(times reflex) derivative"].describe())
    assert_true(Expr["double derivative"].describe() != Expr["(plus reflex) derivative"].describe())
    var large = Noun(1.0e308)
    assert_true(isinf(Expr["square derivative"].monad(large).as_float()))
    assert_true(isinf(Expr["(times reflex) derivative"].monad(large).as_float()))
    same(Expr["double derivative"].monad(large), Noun(2.0))
    same(Expr["(plus reflex) derivative"].monad(large), Noun(2.0))
    var infinity = Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000)))
    same(Expr["square derivative derivative"].monad(infinity), Noun(2.0))
    assert_true(isnan(Expr["(times reflex) derivative derivative"].monad(infinity).as_float()))

    var env = Bindings()
    env.assign("x", large.copy())
    var seed = Noun(0.25)
    # Replay the retained square pullback using the *delegated* double
    # value evaluator. Changing the primal body leaves this schedule intact.
    var scheduled = Times.dyad(seed, NamedDouble.monad(large))
    assert_true(isinf(scheduled.as_float()))
    same(ArrayGrad["square x"].pullback(env, seed).lookup("x"), scheduled)
    same(ArrayGrad["x times x"].pullback(env, seed).lookup("x"), Noun(5.0e307))

    # At seed zero the distinction strengthens to NaN versus positive zero.
    assert_true(isnan(ArrayGrad["square x"].pullback(env, Noun(0.0)).lookup("x").as_float()))
    same(ArrayGrad["x times x"].pullback(env, Noun(0.0)).lookup("x"), Noun(0.0))


def main() raises:
    interface[NamedSquare, "square", "nand", "*:", "square", "nand has no empty insertion identity"]()
    interface[NamedDouble, "double", "nor", "+:", "double", "nor has no empty insertion identity"]()
    print("named rank, domain, diagnostics, Float64 bits and insert: PASS")
    nor_dependency()
    print("shared AND and its admission controls: PASS")
    syntax_and_rules()
    print("syntax, optimizer dispatch, derivative and pullback: PASS")
    print("square/double named boundary: PASS")
