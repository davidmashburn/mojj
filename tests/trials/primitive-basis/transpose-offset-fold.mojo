"""Replay the exact staged offset phrases through Mojj's typed rank adapter."""

from std.collections import List
from std.math import inf
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun
from mojj._session import Session, evaluate
from mojj._verb_base import Verb, WHOLE_NOUN_RANK
from mojj.array_modifiers import Rank
from mojj.arrays import Transpose
from mojj.nouns import VECTOR_RANK


struct OffsetTransposeCell(Verb):
    @staticmethod
    def monad(source: Noun) raises -> Noun:
        raise Error("Offset trial covers dyadic transpose")

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def dyad(axes: Noun, source: Noun) raises -> Noun:
        var env = Session()
        env.assign("axes", axes.copy())
        env.assign("source", source.copy())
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
        env.assign("outShape", evaluate["axisOrder gather sourceShape"](env))
        env.assign("nonempty", evaluate["times insert 0 less sourceShape"](env))
        env.assign("safeSource", evaluate["sourceShape times nonempty"](env))
        env.assign("safeOut", evaluate["outShape times nonempty"](env))
        env.assign("sourceStrides", evaluate["behead reverse numpy.cumprod reverse (safeSource append checkedUnit)"](env))
        env.assign("digitSteps", evaluate["axisOrder gather sourceStrides"](env))
        env.assign("controls", evaluate["(safeOut stitch digitSteps) append (0 stitch 0)"](env))
        env.assign("sourceIndices", evaluate["ravel head (((((1 bind append) of shape) reshape right) of ravel of (((iota of head of left) times (tail of left)) (plus table) (head of right))) insert) controls"](env))
        env.assign("derived", evaluate["outShape reshape sourceIndices gather ravel source"](env))
        return env.lookup("derived")

    @staticmethod
    def describe() -> String:
        return "staged offset transpose cell"


# The explicit Rank operand uses Int.MAX for whole. Negative operands are relative.
comptime OffsetTranspose = Rank[OffsetTransposeCell, Int.MAX, VECTOR_RANK, Int.MAX]
comptime OffsetMatrices = Rank[OffsetTransposeCell, Int.MAX, VECTOR_RANK, 2]
comptime NativeMatrices = Rank[Transpose, Int.MAX, VECTOR_RANK, 2]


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


def enumerate_controls(
    source: Noun, mut axes: List[Int], mut tried: Int, mut accepted: Int,
) raises:
    var control = Noun(axes.copy())
    var native_failure = fails_dyad[Transpose](control, source)
    assert_equal(fails_dyad[OffsetTranspose](control, source), native_failure)
    tried += 1
    if not native_failure:
        assert_same(OffsetTranspose.dyad(control, source), Transpose.dyad(control, source))
        accepted += 1
    if len(axes) < source.rank + 1:
        for axis in range(-source.rank - 1, source.rank + 1):
            axes.append(axis)
            enumerate_controls(source, axes, tried, accepted)
            _ = axes.pop()


def check_accept(axes: Noun, source: Noun) raises:
    assert_same(OffsetTranspose.dyad(axes, source), Transpose.dyad(axes, source))


def check_reject(axes: Noun, source: Noun) raises:
    assert_true(fails_dyad[Transpose](axes, source))
    assert_true(fails_dyad[OffsetTranspose](axes, source))


def check_framed_empty_and_malformed_control() raises:
    var axes = Noun(List[Int]([-2, -1])).with_shape([2, 1])
    var empty_source = Noun(List[Bool]()).with_shape([0, 2])
    var padded = Noun(List[Bool](length=8, fill=False)).with_shape([2, 2, 2])
    assert_same(Transpose.dyad(axes, empty_source), padded)
    assert_same(OffsetTranspose.dyad(axes, empty_source), padded)

    var huge_empty = Noun(List[Float64]()).with_shape([0, Int.MAX, 2])
    var split_order = Noun(List[Int]([0, 1])).with_shape([2, 1])
    with assert_raises(contains="shape atom count overflows Int"):
        _ = Transpose.dyad(split_order, huge_empty)
    with assert_raises(contains="shape atom count overflows Int"):
        _ = OffsetTranspose.dyad(split_order, huge_empty)

    var matrix = Expr["2 3 reshape iota 6"].value()
    var malformed_control = Noun(0)
    malformed_control.float_values.append(0.0)
    assert_true(fails_dyad[Transpose](malformed_control, matrix))
    assert_same(OffsetTranspose.dyad(malformed_control, matrix),
                Expr["3 2 reshape 0 3 1 4 2 5"].value())
    print("Empty cells pad to eight Bool atoms, framed extents can overflow, and malformed controls differ")


def main() raises:
    var ints = List[Int]([Int.MIN, Int.MAX, -1, 0, 1, 9007199254740993])
    var floats = List[Float64]([
        -0.0, 0.0, bitcast[DType.float64](UInt64(0x7ff0000000000001)),
        bitcast[DType.float64](UInt64(0xfff8000000001234)), inf[DType.float64](), -inf[DType.float64](),
    ])
    var bools = List[Bool]([True, False, False, True, True, False])
    var matrix = Noun(ints.copy()).with_shape([2, 3])
    var targets: List[Noun] = [
        Noun(-0.0), Noun(floats.copy()), matrix.copy(), Noun(bools.copy()).with_shape([2, 3]),
        Noun(floats.copy()).with_shape([2, 1, 3]), Noun(List[Bool]()).with_shape([2, 0, 3]),
    ]
    var tried = 0
    var accepted = 0
    for i in range(len(targets)):
        var source = targets[i].copy()
        var axes = List[Int]()
        enumerate_controls(source, axes, tried, accepted)
    print("Signed Int64 vector controls:", tried, "accepted:", accepted)

    var partial = OffsetTranspose.dyad(Noun(0), Expr["2 3 2 reshape iota 12"].value())
    assert_equal(partial.dims(), [3, 2, 2])
    assert_equal(partial.int_values, [0, 6, 1, 7, 2, 8, 3, 9, 4, 10, 5, 11])
    check_accept(Noun(True), matrix)
    check_accept(Noun(List[Bool]([True, False])), matrix)
    check_accept(Noun(1.0 - 1.0 / 35184372088832.0), matrix)
    check_accept(Noun(List[Float64]([-1.0 + 1.0 / 35184372088832.0, -0.0])), matrix)
    check_reject(Noun(1.0 - 1.0 / 8796093022208.0), matrix)
    check_reject(Noun(List[Float64]([1.0, -1.0])), matrix)
    check_reject(Noun(inf[DType.float64]()), matrix)
    check_reject(Noun(Int.MIN), matrix)
    check_reject(Noun(Int.MAX), matrix)

    # The default right cell is the whole source. Finite right rank
    # is a separate lift, with prefix agreement when both sides are framed.
    var controls = Noun(List[Int]([0, 1])).with_shape([2, 1])
    check_accept(controls, matrix)
    assert_equal(OffsetTranspose.dyad(controls, matrix).dims(), [2, 3, 3])
    check_accept(Noun(List[Int]()).with_shape([0, 1]), matrix)
    check_reject(Noun(List[Int]()).with_shape([0, 2]), matrix)
    var framed_source = Expr["2 2 3 reshape iota 12"].value()
    assert_same(OffsetMatrices.dyad(controls, framed_source), NativeMatrices.dyad(controls, framed_source))
    assert_same(OffsetMatrices.dyad(Noun(0), framed_source), NativeMatrices.dyad(Noun(0), framed_source))
    assert_same(OffsetMatrices.dyad(controls, framed_source.with_shape([2, 1, 2, 3])),
                NativeMatrices.dyad(controls, framed_source.with_shape([2, 1, 2, 3])))
    var incompatible = Expr["3 2 3 reshape iota 18"].value()
    assert_true(fails_dyad[OffsetMatrices](controls, incompatible))
    assert_true(fails_dyad[NativeMatrices](controls, incompatible))
    var empty_frame = Noun(List[Bool]()).with_shape([0, 2, 3])
    assert_same(OffsetMatrices.dyad(Noun(0), empty_frame), NativeMatrices.dyad(Noun(0), empty_frame))
    print("Left and right frames, prefix agreement, padding and empty prototypes agree")

    var huge_empty = Noun(List[Float64]()).with_shape([0, Int.MAX, 2])
    check_accept(Noun(0), huge_empty)
    assert_equal(OffsetTranspose.dyad(Noun(0), huge_empty).dims(), [Int.MAX, 2, 0])
    check_reject(Noun(List[Int]([0, -3])), huge_empty)
    var high_dims = List[Int](length=65, fill=1)
    high_dims[0] = 2
    high_dims[64] = 3
    var high_rank = Noun(bools^).with_shape(high_dims)
    check_accept(Noun(0), high_rank)
    assert_equal(OffsetTranspose.dyad(Noun(0), high_rank).axis_length(64), 2)

    # Ravel/gather can discard inactive storage that native transpose validates.
    var malformed = Noun(True)
    malformed.float_values.append(17.0)
    var no_axes = Noun(List[Int]())
    assert_true(fails_dyad[Transpose](no_axes, malformed))
    assert_same(OffsetTranspose.dyad(no_axes, malformed), Noun(True))
    print("Rank 65, huge empty, invalid empty controls and malformed storage boundary checked")

    # A digit vector and the current suffix vector need a Cartesian sum.
    var agreement_failed = False
    try:
        _ = Expr["0 3 plus 0 1 2"].value()
    except:
        agreement_failed = True
    assert_true(agreement_failed)
    assert_same(Expr["0 3 (plus table) 0 1 2"].value(),
                Noun(List[Int]([0, 1, 2, 3, 4, 5])).with_shape([2, 3]))
    print("Plain plus rejects unequal vector lengths. Plus table assembles the offsets")
    check_framed_empty_and_malformed_control()
