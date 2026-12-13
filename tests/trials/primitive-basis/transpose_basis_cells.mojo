"""Replay the staged transpose cell phrases and compare J's native rank behavior."""

from std.collections import List
from std.math import inf
from std.memory import bitcast
from std.testing import assert_equal, assert_true

from mojj import Expr, Noun
from mojj._session import Session, evaluate
from mojj._verb_base import Verb, WHOLE_NOUN_RANK
from mojj.array_modifiers import Rank, Table
from mojj.arrays import ShapeReshape, Transpose
from mojj.nouns import VECTOR_RANK
from mojj.verbs import Atop, Insert


def packed_monad(source: Noun) raises -> Noun:
    var env = Session()
    env.assign("source", source.copy())
    env.assign("sourceShape", evaluate["shape source"](env))
    env.assign("nonempty", evaluate["times insert 0 less sourceShape"](env))
    env.assign("keep", evaluate["(1 less sourceShape) times nonempty"](env))
    env.assign("picked", evaluate["(minus plus insert keep) take numpy.argsort keep"](env))
    env.assign("compactShape", evaluate["(picked gather sourceShape) append nonempty"](env))
    env.assign("packed", evaluate["compactShape reshape ravel source"](env))
    env.assign("derived", evaluate["(reverse sourceShape) reshape ravel numpy.transpose packed"](env))
    return env.lookup("derived")


def permute(mut env: Session) raises -> Noun:
    env.assign("outShape", evaluate["axisOrder gather sourceShape"](env))
    env.assign("nonempty", evaluate["times insert 0 less sourceShape"](env))
    env.assign("safeSource", evaluate["sourceShape times nonempty"](env))
    env.assign("safeOut", evaluate["outShape times nonempty"](env))
    env.assign("sourceStrides", evaluate["behead reverse numpy.cumprod reverse (safeSource append checkedUnit)"](env))
    env.assign("outStrides", evaluate["behead reverse numpy.cumprod reverse (safeOut append 1)"](env))
    env.assign("sourceSteps", evaluate["axisOrder gather sourceStrides"](env))
    env.assign("sites", evaluate["iota times insert safeOut"](env))
    env.assign("starts", evaluate["0 equal outStrides (residue table) sites"](env))
    env.assign("counts", evaluate["(numpy.cumsum axis 1) (starts minus 0)"](env))
    env.assign("coordinates", evaluate["outShape residue (counts minus 1)"](env))
    env.assign("sourceIndices", evaluate["plus insert sourceSteps times coordinates"](env))
    env.assign("derived", evaluate["outShape reshape sourceIndices gather ravel source"](env))
    return env.lookup("derived")


struct GatherTransposeCell(Verb):
    @staticmethod
    def monad(source: Noun) raises -> Noun:
        var env = Session()
        env.assign("source", source.copy())
        env.assign("sourceShape", evaluate["shape source"](env))
        env.assign("axisRange", evaluate["iota shape sourceShape"](env))
        env.assign("axisOrder", evaluate["reverse axisRange"](env))
        env.assign("checkedUnit", evaluate["1"](env))
        return permute(env)

    @staticmethod
    def dyad(axes: Noun, source: Noun) raises -> Noun:
        var env = Session()
        env.assign("source", source.copy())
        env.assign("axes", axes.copy())
        env.assign("sourceShape", evaluate["shape source"](env))
        env.assign("axisRange", evaluate["iota shape sourceShape"](env))
        env.assign("normalAxes", evaluate["(ravel axes) gather axisRange"](env))
        env.assign("hits", evaluate["normalAxes (equal table) axisRange"](env))
        env.assign("axisCounts", evaluate["plus insert hits"](env))
        env.assign("checkedUnit", evaluate["(1 minus times insert axisCounts less 2) gather 1"](env))
        env.assign("priorities", evaluate["(iota shape normalAxes) plus head shape sourceShape"](env))
        env.assign("moveKeys", evaluate["plus insert priorities times hits"](env))
        env.assign("keepKeys", evaluate["axisRange times 0 equal axisCounts"](env))
        env.assign("axisOrder", evaluate["numpy.argsort keepKeys plus moveKeys"](env))
        return permute(env)

    @staticmethod
    def describe() -> String:
        return "staged gather cell"

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK


# Public rank semantics, exercised through the typed adapter. No host index math.
comptime Candidate = Rank[GatherTransposeCell, Int.MAX, VECTOR_RANK, Int.MAX]


def assert_same(actual: Noun, expected: Noun) raises:
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.length(), expected.length())
    for i in range(expected.length()):
        if expected.is_int():
            assert_equal(actual.at(i).as_int(), expected.at(i).as_int())
        elif expected.is_bool():
            assert_equal(actual.at(i).as_bool(), expected.at(i).as_bool())
        else:
            assert_equal(
                bitcast[DType.uint64](actual.at(i).as_float()),
                bitcast[DType.uint64](expected.at(i).as_float()),
            )


def fails_dyad[Op: Verb](axes: Noun, source: Noun) -> Bool:
    try:
        _ = Op.dyad(axes, source)
    except:
        return True
    return False


def fails_monad[Op: Verb](source: Noun) -> Bool:
    try:
        _ = Op.monad(source)
    except:
        return True
    return False


def numpy_rejects(source: Noun) -> Bool:
    try:
        _ = Expr["numpy.transpose"].monad(source)
    except:
        return True
    return False


def enumerate_controls(
    source: Noun, mut axes: List[Int], mut tried: Int, mut accepted: Int,
) raises:
    var control = Noun(axes.copy())
    var native_failure = fails_dyad[Transpose](control, source)
    assert_equal(fails_dyad[Candidate](control, source), native_failure)
    tried += 1
    if not native_failure:
        assert_same(Candidate.dyad(control, source), Transpose.dyad(control, source))
        accepted += 1
    if len(axes) < source.rank + 1:
        for axis in range(-source.rank - 1, source.rank + 1):
            axes.append(axis)
            enumerate_controls(source, axes, tried, accepted)
            _ = axes.pop()


def check_accept(axes: Noun, source: Noun) raises:
    assert_same(Candidate.dyad(axes, source), Transpose.dyad(axes, source))


def check_reject(axes: Noun, source: Noun) raises:
    assert_true(fails_dyad[Transpose](axes, source))
    assert_true(fails_dyad[Candidate](axes, source))


def main() raises:
    var ints = List[Int]([Int.MIN, Int.MAX, -1, 0, 1, 2])
    var floats = List[Float64]([
        -0.0, 0.0, bitcast[DType.float64](UInt64(0x7ff0000000000001)),
        bitcast[DType.float64](UInt64(0xfff8000000001234)), inf[DType.float64](), -inf[DType.float64](),
    ])
    var bools = List[Bool]([True, False, False, True, True, False])
    var matrix = Noun(ints.copy()).with_shape([2, 3])
    var rank_three = Noun(floats.copy()).with_shape([2, 1, 3])
    var bool_matrix = Noun(bools.copy()).with_shape([2, 3])
    var empty = Noun(List[Bool]()).with_shape([2, 0, 3])
    var targets: List[Noun] = [Noun(-0.0), matrix.copy(), bool_matrix.copy(),
                              rank_three.copy(), empty.copy(), Noun(floats.copy())]
    var tried = 0
    var accepted = 0
    for i in range(len(targets)):
        var source = targets[i].copy()
        assert_same(Candidate.monad(source), Transpose.monad(source))
        assert_same(packed_monad(source), Transpose.monad(source))
        assert_same(Expr["numpy.transpose"].monad(source), Transpose.monad(source))
        var axes = List[Int]()
        enumerate_controls(source, axes, tried, accepted)
    print("Signed Int64 vector controls:", tried, "accepted:", accepted)

    # Partial lists and empty controls are accepted; signed controls normalize
    # before duplicate checks. Verify a nontrivial partial output independently.
    var simple = Expr["2 3 2 reshape iota 12"].value()
    var partial = Candidate.dyad(Noun(0), simple)
    assert_equal(partial.dims(), [3, 2, 2])
    assert_equal(partial.int_values, [0, 6, 1, 7, 2, 8, 3, 9, 4, 10, 5, 11])
    check_accept(Noun(True), matrix)
    check_accept(Noun(False), matrix)
    check_accept(Noun(List[Bool]([True, False])), matrix)
    check_accept(Noun(1.0 - (1.0 / 35184372088832.0)), matrix)
    check_accept(Noun(List[Float64]([-1.0 + (1.0 / 35184372088832.0), -0.0])), matrix)
    check_accept(Noun(List[Float64]()), matrix)
    check_reject(Noun(1.0 - (1.0 / 8796093022208.0)), matrix)
    check_reject(Noun(List[Float64]([1.0, -1.0])), matrix)
    check_reject(Noun(inf[DType.float64]()), matrix)
    check_reject(Noun(-inf[DType.float64]()), matrix)
    check_reject(Noun(bitcast[DType.float64](UInt64(0x7ff8000000000001))), matrix)
    check_reject(Noun(Float64(Int.MAX)), matrix)
    check_reject(Noun(Float64(Int.MIN)), matrix)
    check_reject(Noun(Int.MIN), matrix)
    check_reject(Noun(Int.MAX), matrix)
    print("Bool, tolerant Float64 and extreme controls agree")

    # The typed rank wrapper also exercises native empty-frame prototypes,
    # variable cell shapes and frame padding.
    var controls = Noun(List[Int]([0, 1])).with_shape([2, 1])
    check_accept(controls, matrix)
    var framed = Candidate.dyad(controls, matrix)
    assert_equal(framed.dims(), [2, 3, 3])
    assert_equal(GatherTransposeCell.dyad(controls, matrix).dims(), [2, 3])
    assert_equal(framed.int_values, [Int.MIN, 0, 0, Int.MAX, 1, 0, -1, 2, 0,
                                    Int.MIN, Int.MAX, -1, 0, 1, 2, 0, 0, 0])
    check_accept(Noun(List[Bool]()).with_shape([0, 1]), matrix)
    check_accept(Noun(List[Int]()).with_shape([2, 0]), matrix)
    check_accept(Noun(List[Float64]()).with_shape([0, 0]), matrix)
    check_reject(Noun(List[Int]()).with_shape([0, 2]), matrix)
    check_reject(Noun(List[Int]([0, 1, 1, -1])).with_shape([2, 2]), matrix)

    assert_same(Atop[ShapeReshape, Candidate].dyad(controls, matrix),
                Atop[ShapeReshape, Transpose].dyad(controls, matrix))
    assert_same(Table[Candidate].dyad(controls, matrix),
                Table[Transpose].dyad(controls, matrix))
    var fold_data = Noun(List[Int]([0, 1])).with_shape([2, 1])
    assert_same(Insert[Candidate].monad(fold_data), Insert[Transpose].monad(fold_data))
    assert_true(fails_monad[Insert[Candidate]](Noun(List[Int]())))
    assert_true(fails_monad[Insert[Transpose]](Noun(List[Int]())))
    print("Framed controls, prototypes, Atop, Table and Insert agree on selected cases")

    # No allocation proportional to Int.MAX. Native transpose does not
    # compute empty strides, and the new gather masks them before multiplying.
    var huge_empty = Noun(List[Float64]()).with_shape([0, Int.MAX, 2])
    var huge_expected = Transpose.monad(huge_empty)
    assert_equal(huge_expected.dims(), [2, Int.MAX, 0])
    assert_same(Candidate.monad(huge_empty), huge_expected)
    assert_same(packed_monad(huge_empty), huge_expected)
    check_accept(Noun(0), huge_empty)
    assert_true(numpy_rejects(huge_empty))
    var high_dims = List[Int](length=65, fill=1)
    high_dims[0] = 2
    high_dims[64] = 3
    var high_rank = Noun(bools.copy()).with_shape(high_dims)
    assert_same(Candidate.monad(high_rank), Transpose.monad(high_rank))
    assert_same(packed_monad(high_rank), Transpose.monad(high_rank))
    assert_same(packed_monad(Noun(17)), Noun(17))
    assert_same(packed_monad(Noun(List[Int]())), Noun(List[Int]()))
    assert_equal(Transpose.monad(high_rank).axis_length(0), 3)
    assert_equal(Expr["numpy.transpose rank 64"].monad(high_rank).axis_length(0), 2)
    assert_true(numpy_rejects(high_rank))
    check_accept(Noun(-1), high_rank)
    print("Retained numpy.transpose rejects rank 65 and the huge empty shape")

    var old_stride_failed = False
    try:
        _ = Expr["behead of (times insert suffix) of (append bind 1)"].monad(Noun(huge_empty.dims()))
    except e:
        old_stride_failed = "overflow" in String(e)
    assert_true(old_stride_failed)
    var quotient = Expr["floor 9007199254740995 divide 2"].value()
    assert_equal(quotient.as_int(), 4503599627370498)
    assert_equal(9007199254740995 // 2, 4503599627370497)
    print("Unmasked suffix strides overflow and floor/divide misrounds the exact quotient")

    var malformed = Noun(True)
    malformed.float_values.append(17.0)
    assert_true(fails_monad[Transpose](malformed))
    assert_true(fails_dyad[Transpose](Noun(List[Int]()), malformed))
    assert_same(Candidate.monad(malformed), Noun(True))
    assert_same(packed_monad(malformed), Noun(True))
    assert_same(Candidate.dyad(Noun(List[Int]()), malformed), Noun(True))
    print("Native transpose rejects foreign scalar storage that the gather bypasses")
