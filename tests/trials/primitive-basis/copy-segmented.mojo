"""Typed controls for the exact authored band stages emitted by copy-segmented.py."""

from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Noun
from mojj._session import Session
from mojj._verb_base import Verb, WHOLE_NOUN_RANK
from mojj.array_modifiers import Rank
from mojj.arrays import Copy

from copy_segmented_recipe import append_band, replay_both_cell, replay_copy_cell


struct SegmentedCopyCell(Verb):
    @staticmethod
    def monad(y: Noun) raises -> Noun:
        raise Error("segmented copy requires two arguments")

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        return replay_copy_cell(x, y)

    @staticmethod
    def describe() -> String:
        return "staged segmented copy cell"

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK


comptime RankedCopy = Rank[SegmentedCopyCell, Int.MAX, 1, Int.MAX]


def same(actual: Noun, expected: Noun) raises:
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.dims(), expected.dims())
    if expected.is_float64():
        for i in range(expected.length()):
            assert_equal(bitcast[DType.uint64](actual.at(i).float_value),
                         bitcast[DType.uint64](expected.at(i).float_value))
    elif expected.is_bool():
        assert_equal(actual.bool_values, expected.bool_values)
    else:
        assert_equal(actual.int_values, expected.int_values)


def agrees(x: Noun, y: Noun) raises:
    var expected = Copy.dyad(x, y)
    same(replay_copy_cell(x, y), expected)
    same(replay_copy_cell(x, y, wide=True), expected)
    same(replay_both_cell(x, y), expected)
    same(replay_both_cell(x, y, wide=True), expected)


def rejected(x: Noun, y: Noun) raises:
    with assert_raises():
        _ = Copy.dyad(x, y)
    with assert_raises():
        _ = replay_copy_cell(x, y)
    with assert_raises():
        _ = replay_both_cell(x, y)


def maximum_offset() raises:
    var env = Session()
    env.assign("bandWidth", Noun(3))
    env.assign("demand", Noun(Int.MAX))
    env.assign("offset", Noun(Int.MAX - 3))
    env.assign("ends", Noun(List[Int]([Int.MAX - 2, Int.MAX - 2, Int.MAX])))
    env.assign("source", Noun(List[Bool]([False, False, True])))
    env.assign("joined", Noun(List[Bool]()))
    append_band(env)
    assert_equal(env.lookup("offset").as_int(), Int.MAX)
    assert_equal(env.lookup("sites").as_ints(), [Int.MAX - 2, Int.MAX - 1, Int.MAX])
    same(env.lookup("joined"), Noun(List[Bool]([False, True, True])))
    append_band(env)
    assert_equal(env.lookup("offset").as_int(), Int.MAX)
    assert_equal(env.lookup("sites").length(), 0)
    same(env.lookup("joined"), Noun(List[Bool]([False, True, True])))


def check_count_capacity() raises:
    # The conversion appends an axis to a copied vector of control extents.
    for exponent in range(10):
        var n = 1 << exponent
        var original = List[Int](length=n, fill=0)
        var shape = original.copy()
        assert_equal(shape.capacity(), n)
        shape.append(0)
        assert_equal(shape.capacity(), 2 * n)


def main() raises:
    check_count_capacity()
    var pairs = Noun(List[Int]([10, 11, 20, 21, 30, 31, 40, 41])).with_shape([4, 2])
    var bits = Noun(List[Float64]([bitcast[DType.float64](UInt64(0x8000000000000000)),
                                  bitcast[DType.float64](UInt64(0x7ff8000000001234)),
                                  9.0, -3.0])).with_shape([2, 1, 2])
    for pattern in range(256):
        var digits = pattern
        var counts = List[Int]()
        for _ in range(4):
            counts.append(digits % 4)
            digits //= 4
        agrees(Noun(counts^), pairs)

    agrees(Noun(List[Int]([5, 0, 1, 4])), pairs)
    agrees(Noun(List[Int]([5, 0, 1, 6])), pairs)
    agrees(Noun(List[Float64]([2.000000000000001, 4.0])), bits)
    agrees(Noun(3), Noun(List[Bool]([True, False, True, True])))
    agrees(Noun(100), Noun(False))
    agrees(Noun(List[Int]([0, 5, 0, 4])), Noun(9_007_199_254_740_993))
    agrees(Noun(List[Int]()), Noun(7))
    agrees(Noun(0), pairs)

    var huge_tail = Noun(List[Bool]()).with_shape([1, Int.MAX, 0, 2])
    agrees(Noun(Int.MAX), huge_tail)
    var huge_empty = Noun(List[Bool]()).with_shape([0, Int.MAX, 2])
    agrees(Noun(Int.MAX), huge_empty)
    agrees(Noun(1), Noun(List[Bool]()).with_shape([Int.MAX, 0]))

    rejected(Noun(List[Int]([5, 1, 4])), pairs)
    rejected(Noun(List[Int]([0, -1, 0, 0])), pairs)
    rejected(Noun(0.5), bits)
    rejected(Noun(Int.MAX), bits)
    rejected(Noun(List[Int]([Int.MAX, 1])), Noun(List[Bool]()).with_shape([2, 0]))

    var too_many = Noun(List[Int]([5, 0, 1, 7]))
    with assert_raises():
        _ = replay_copy_cell(too_many, pairs)
    var larger = Copy.dyad(too_many, pairs)
    same(replay_copy_cell(too_many, pairs, wide=True), larger)
    same(replay_both_cell(too_many, pairs), larger)
    var many_rows = Noun(List[Bool](length=13, fill=True))
    with assert_raises():
        _ = replay_both_cell(Noun(1), many_rows)
    same(replay_both_cell(Noun(1), many_rows, wide=True), many_rows)

    var framed = Noun(List[Int]([1, 0, 1, 4, 2, 0, 1, 1])).with_shape([2, 4])
    same(RankedCopy.dyad(framed, pairs), Copy.dyad(framed, pairs))
    var no_frames = Noun(List[Int]()).with_shape([0, 4])
    same(RankedCopy.dyad(no_frames, pairs), Copy.dyad(no_frames, pairs))
    maximum_offset()

    print("Segmented COPY matched 267 direct cases in four configurations, five common rejections, two coverage controls, two rank cases, and maximum offset")
