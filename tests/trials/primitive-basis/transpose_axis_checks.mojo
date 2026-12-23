"""Common payload and frame checks for both staged transpose cells."""

from std.math import inf, nan
from std.memory import bitcast
from std.testing import assert_equal, assert_true

from mojj import Noun
from mojj._verb_base import Verb, WHOLE_NOUN_RANK
from mojj.array_modifiers import Rank
from mojj.arrays import Iota, Transpose
from mojj.nouns import VECTOR_RANK


struct AxisOrderCell[operation: def(Noun, Noun) raises thin -> Noun](Verb):
    @staticmethod
    def dyad(axes: Noun, source: Noun) raises -> Noun:
        return Self.operation(axes, source)

    @staticmethod
    def monad(y: Noun) raises -> Noun:
        raise Error("axis-order trial requires an axis control")

    @staticmethod
    def describe() -> String:
        return "staged axis order and offset transpose"

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK


comptime NativeMatrices = Rank[Transpose, Int.MAX, VECTOR_RANK, 2]


def same(actual: Noun, expected: Noun) raises:
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.length(), expected.length())
    for index in range(expected.length()):
        if expected.is_int():
            assert_equal(actual.at(index).as_int(), expected.at(index).as_int())
        elif expected.is_bool():
            assert_equal(actual.at(index).as_bool(), expected.at(index).as_bool())
        else:
            assert_equal(bitcast[DType.uint64](actual.at(index).as_float()),
                         bitcast[DType.uint64](expected.at(index).as_float()))


def rejects[Operation: Verb](axes: Noun, source: Noun) -> Bool:
    try:
        _ = Operation.dyad(axes, source)
    except:
        return True
    return False


def compare[Candidate: Verb, Oracle: Verb](axes: Noun, source: Noun) raises -> Bool:
    if rejects[Oracle](axes, source):
        assert_true(rejects[Candidate](axes, source))
        return False
    same(Candidate.dyad(axes, source), Oracle.dyad(axes, source))
    return True


def signed_controls[AxisOrderTranspose: Verb](source: Noun, prefix: List[Int], mut checked: Int, mut accepted: Int) raises:
    checked += 1
    accepted += Int(compare[AxisOrderTranspose, Transpose](Noun(prefix.copy()), source))
    if len(prefix) == 3:
        return
    for control in range(-source.rank, source.rank):
        var extended = prefix.copy()
        extended.append(control)
        signed_controls[AxisOrderTranspose](source, extended, checked, accepted)


def check[operation: def(Noun, Noun) raises thin -> Noun]() raises:
    comptime Cell = AxisOrderCell[operation]
    comptime AxisOrderTranspose = Rank[Cell, Int.MAX, VECTOR_RANK, Int.MAX]
    comptime AxisOrderMatrices = Rank[Cell, Int.MAX, VECTOR_RANK, 2]
    var matrix = Iota.monad(Noun(List[Int]([2, 3])))
    var rank_three = Iota.monad(Noun(List[Int]([2, 1, 3])))
    var bits: List[Float64] = [
        -0.0, 0.0, bitcast[DType.float64](UInt64(0x7ff0000000000001)),
        bitcast[DType.float64](UInt64(0xfff8000000001234)), inf[DType.float64](), -inf[DType.float64](),
    ]
    var float_source = Noun(bits^).with_shape([3, 2])
    var bool_source = Noun(List[Bool]()).with_shape([2, 0, 3])
    var checked = 0
    var accepted = 0
    for source in [Noun(-0.0), matrix.copy(), rank_three^, float_source^, bool_source.copy()]:
        signed_controls[AxisOrderTranspose](source, List[Int](), checked, accepted)
    print(checked, "signed control vectors;", accepted, "bit-exact accepted results")

    var documented_source = Iota.monad(Noun(List[Int]([2, 3, 4])))
    var documented_axes = Noun(List[Int]([-1, 0]))
    assert_true(compare[AxisOrderTranspose, Transpose](documented_axes, documented_source))
    assert_equal(AxisOrderTranspose.dyad(documented_axes, documented_source).dims(), [3, 4, 2])
    assert_true(compare[AxisOrderTranspose, Transpose](Noun(True), matrix))
    assert_true(compare[AxisOrderTranspose, Transpose](Noun(List[Bool]([True, False])), matrix))
    assert_true(compare[AxisOrderTranspose, Transpose](Noun(1.0 - 1.0 / 35184372088832.0), matrix))
    assert_true(compare[AxisOrderTranspose, Transpose](Noun(List[Float64]([-1.0, -0.0])), matrix))
    for axes in [
        Noun(1.0 - 1.0 / 8796093022208.0), Noun(inf[DType.float64]()),
        Noun(nan[DType.float64]()), Noun(Int.MIN), Noun(Int.MAX), Noun(-3), Noun(2),
        Noun(List[Float64]([1.0, -1.0])), Noun(List[Int]([1, -1])),
    ]:
        assert_true(not compare[AxisOrderTranspose, Transpose](axes, matrix))
    assert_true(not compare[AxisOrderTranspose, Transpose](Noun(0), Noun(7)))
    assert_true(not compare[AxisOrderTranspose, Transpose](Noun(List[Int]([2, -1])), bool_source))
    print("5 accepted and 11 rejected scalar, range and normalization probes")

    var huge_empty = Noun(List[Int]()).with_shape([0, Int.MAX, 2])
    var moved_empty = Noun(List[Int]([-3]))
    assert_true(compare[AxisOrderTranspose, Transpose](moved_empty, huge_empty))
    assert_equal(AxisOrderTranspose.dyad(moved_empty, huge_empty).dims(), [Int.MAX, 2, 0])
    var high_dims = List[Int](length=65, fill=1)
    high_dims[0] = 0
    high_dims[1] = Int.MAX
    high_dims[2] = 2
    var high_rank = Noun(List[Bool]()).with_shape(high_dims)
    var all_reversed = List[Int]()
    for axis in range(64, -1, -1):
        all_reversed.append(axis - 65)
    assert_true(compare[AxisOrderTranspose, Transpose](Noun(all_reversed^), high_rank))
    print("2 huge-empty comparisons, including every axis at rank 65")

    var controls = Noun(List[Int]([0, 1])).with_shape([2, 1])
    var framed = Iota.monad(Noun(List[Int]([2, 2, 3])))
    assert_true(compare[AxisOrderTranspose, Transpose](controls, matrix))
    assert_true(compare[AxisOrderMatrices, NativeMatrices](controls, framed))
    assert_true(compare[AxisOrderMatrices, NativeMatrices](controls, framed.with_shape([2, 1, 2, 3])))
    assert_true(compare[AxisOrderMatrices, NativeMatrices](Noun(0), framed))
    var incompatible = Iota.monad(Noun(List[Int]([3, 2, 3])))
    assert_true(not compare[AxisOrderMatrices, NativeMatrices](controls, incompatible))
    assert_true(compare[AxisOrderMatrices, NativeMatrices](Noun(0), Noun(List[Bool]()).with_shape([0, 2, 3])))
    assert_true(compare[AxisOrderTranspose, Transpose](Noun(List[Int]()).with_shape([0, 1]), matrix))
    assert_true(not compare[AxisOrderTranspose, Transpose](Noun(List[Int]()).with_shape([0, 2]), matrix))
    print("8 rank-frame comparisons, including 2 matching rejections")
