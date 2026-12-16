"""Exact shape/type/bit and diagnostic comparison against production Copy."""

from std.collections import List
from std.math import inf, nan
from std.memory import bitcast
from std.testing import assert_equal, assert_true

from mojj._verb_base import Verb
from mojj.array_modifiers import Rank
from mojj.arrays import Copy, Iota
from mojj.nouns import Noun
from mojj.verbs import Insert
from models import ReferenceCell, list_map_guard

comptime Lists = Rank[ReferenceCell[False], Int.MAX, 1, Int.MAX]
comptime Coordinates = Rank[ReferenceCell[True], Int.MAX, 1, Int.MAX]


def same(actual: Noun, expected: Noun) raises:
    assert_equal(actual.dims(), expected.dims())
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.length(), expected.length())
    for i in range(expected.length()):
        if expected.is_float64():
            assert_equal(bitcast[DType.uint64](actual.at(i).as_float()),
                         bitcast[DType.uint64](expected.at(i).as_float()))
        elif expected.is_bool():
            assert_equal(actual.at(i).as_bool(), expected.at(i).as_bool())
        else:
            assert_equal(actual.at(i).as_int(), expected.at(i).as_int())


def observe[Op: Verb](counts: Noun, source: Noun, mut value: Noun) -> String:
    try:
        value = Op.dyad(counts, source)
    except err:
        return String(err)
    return ""


def compare[L: Verb = Lists, C: Verb = Coordinates, O: Verb = Copy](
    counts: Noun, source: Noun, *, expected_error: String = ""
) raises -> Bool:
    var native = Noun(0)
    var listed = Noun(0)
    var tabulated = Noun(0)
    var error = observe[O](counts, source, native)
    assert_equal(observe[L](counts, source, listed), error)
    assert_equal(observe[C](counts, source, tabulated), error)
    if expected_error:
        assert_equal(error, expected_error)
    if error:
        return False
    same(listed, native)
    same(tabulated, native)
    return True


def sweep(source: Noun, prefix: List[Int], mut total: Int, mut accepted: Int) raises:
    total += 1
    accepted += Int(compare(Noun(prefix), source))
    if len(prefix) < 3:
        for count in range(-1, 4):
            var next_counts = prefix.copy()
            next_counts.append(count)
            sweep(source, next_counts, total, accepted)


def anchors() raises:
    var matrix = Iota.monad(Noun(List[Int]([3, 2])))
    var uneven = Noun(List[Int]([2, 0, 1]))
    var expected = Noun(List[Int]([0, 1, 0, 1, 4, 5])).with_shape([3, 2])
    for result in [Lists.dyad(uneven, matrix), Coordinates.dyad(uneven, matrix), Copy.dyad(uneven, matrix)]:
        same(result, expected)
    var pair = Noun(List[Int]([10, 20]))
    var twice = Noun(List[Int]([10, 10, 20, 20]))
    for result in [Lists.dyad(Noun(2), pair), Coordinates.dyad(Noun(2), pair), Copy.dyad(Noun(2), pair)]:
        same(result, twice)
    for result in [Lists.dyad(uneven, Noun(7)), Coordinates.dyad(uneven, Noun(7)), Copy.dyad(uneven, Noun(7))]:
        same(result, Noun(List[Int]([7, 7, 7])))
    for result in [Lists.dyad(Noun(List[Int]()), Noun(7)), Coordinates.dyad(Noun(List[Int]()), Noun(7)), Copy.dyad(Noun(List[Int]()), Noun(7))]:
        same(result, Noun(List[Int]()))
    same(Coordinates.dyad(Noun(0), matrix), Noun(List[Int]()).with_shape([0, 2]))


def boundaries() raises -> Int:
    var total = 0
    var matrix = Iota.monad(Noun(List[Int]([3, 2])))
    for counts in [Noun(True), Noun(False), Noun(-0.0),
                   Noun(List[Bool]([True, False, True])),
                   Noun(1.0 - 1.0 / 35184372088832.0)]:
        assert_true(compare(counts, matrix))
        total += 1
    for value in [0.5, inf[DType.float64](), nan[DType.float64](), Float64(Int.MAX)]:
        assert_true(not compare(Noun(value), matrix,
            expected_error="copy requires an integer within Int64 range"))
        total += 1
    # All conversion precedes both length agreement and nonnegativity.
    for counts in [Noun(List[Float64]([-1.0, 0.5])), Noun(List[Float64]([-1.0, 0.5, 0.0]))]:
        assert_true(not compare(counts, matrix,
            expected_error="copy requires an integer within Int64 range"))
        total += 1
    assert_true(not compare(Noun(List[Int]([-1])), matrix,
        expected_error="copy count and item lengths disagree"))
    total += 1
    assert_true(not compare(Noun(-1), Noun(List[Int]()).with_shape([2, 0]),
        expected_error="copy counts must be nonnegative"))
    total += 1
    var empty = Noun(List[Bool]()).with_shape([2, 0])
    assert_true(not compare(Noun(Int.MAX), empty,
        expected_error="copy result exceeds Int64 range"))
    total += 1
    assert_true(not compare(Noun(List[Int]([Int.MAX, 1])), empty,
        expected_error="Int overflow in copy"))
    total += 1
    assert_true(not compare(Noun(List[Int]([Int.MAX, 1, -1])),
        Noun(List[Bool]()).with_shape([3, 0]), expected_error="Int overflow in copy"))
    total += 1
    assert_true(compare(Noun(Int.MAX), Noun(List[Bool]()).with_shape([1, 2, 0])))
    total += 1
    assert_equal(Coordinates.dyad(Noun(Int.MAX),
        Noun(List[Bool]()).with_shape([1, 2, 0])).dims(), [Int.MAX, 2, 0])
    assert_true(not compare(Noun(Int.MAX // 2), Iota.monad(Noun(List[Int]([2, 2]))),
        expected_error="shape atom count overflows Int"))
    total += 1
    assert_true(not compare(Noun(Int.MAX // 2), Noun(List[Int]([1, 2])),
        expected_error="array storage byte count overflows Int"))
    total += 1
    # The list candidate has an additional address-storage bound. Exercise its
    # preflight directly: constructing the competing enormous result is unsafe.
    var diagnostic: String = ""
    try:
        list_map_guard(Int.MAX)
    except err:
        diagnostic = String(err)
    assert_equal(diagnostic, "list of source items exceeds Int byte range")
    return total


def frames() raises -> Int:
    var matrix = Iota.monad(Noun(List[Int]([3, 2])))
    var counts = Noun(List[Int]([1, 0, 2, 0, 1, 1])).with_shape([2, 3])
    assert_true(compare(counts, matrix))
    comptime L = Rank[ReferenceCell[False], Int.MAX, 1, 1]
    comptime C = Rank[ReferenceCell[True], Int.MAX, 1, 1]
    comptime O = Rank[Copy, Int.MAX, 1, 1]
    var row_counts = Noun(List[Int]([1, 0, 2, 1, 0, 2])).with_shape([3, 2])
    assert_true(compare[L, C, O](row_counts, matrix))
    comptime LE = Rank[ReferenceCell[False], Int.MAX, 1, 2]
    comptime CE = Rank[ReferenceCell[True], Int.MAX, 1, 2]
    comptime OE = Rank[Copy, Int.MAX, 1, 2]
    assert_true(compare[LE, CE, OE](row_counts, Noun(List[Bool]()).with_shape([3, 2, 0])))
    assert_true(not compare[L, C, O](row_counts, matrix.with_shape([2, 3]),
        expected_error="rank frame agreement failed"))
    assert_true(compare(Noun(List[Int]()).with_shape([0, 3]), matrix))
    return 5


def insertion[Op: Verb]() raises:
    same(Insert[Op].monad(Noun(List[Int]([1, 2])).with_shape([2, 1])), Noun(List[Int]([2])))
    var diagnostic: String = ""
    try:
        _ = Insert[Op].monad(Noun(List[Int]()))
    except err:
        diagnostic = String(err)
    assert_equal(diagnostic, "Insert identity is unsupported for this verb")


def substitution_counterexamples() raises:
    same(Copy.monad(Noun(7)), Noun(1))
    var diagnostic: String = ""
    try:
        _ = Coordinates.monad(Noun(7))
    except err:
        diagnostic = String(err)
    assert_equal(diagnostic, "experiment requires dyadic copy")
    assert_equal(Copy.describe(), "copy")
    assert_true(Coordinates.describe() != Copy.describe())
    assert_true(Lists.describe() != Copy.describe())


def main() raises:
    anchors()
    var floats = Noun(List[Float64]([-0.0, 0.0,
        bitcast[DType.float64](UInt64(0x7ff0000000000001)),
        bitcast[DType.float64](UInt64(0xfff8000000001234)),
        inf[DType.float64](), -inf[DType.float64]()])).with_shape([3, 2])
    var total = 0
    var accepted = 0
    for source in [Noun(-0.0), Noun(List[Int]([Int.MIN, 0, Int.MAX])),
                   Iota.monad(Noun(List[Int]([3, 2]))), floats^,
                   Noun(List[Bool]([True, False, True, True, False, False])).with_shape([3, 2]),
                   Noun(List[Bool]()), Noun(List[Int]()).with_shape([3, 0, 2]),
                   Noun(List[Float64]()).with_shape([0, 2])]:
        sweep(source, List[Int](), total, accepted)
        for count in range(-1, 4):
            total += 1
            accepted += Int(compare(Noun(count), source))
    var boundary_count = boundaries()
    var frame_count = frames()
    insertion[Lists]()
    insertion[Coordinates]()
    insertion[Copy]()
    substitution_counterexamples()
    print("count-control sweep:", total, "cases,", accepted, "accepted,", total - accepted, "rejected")
    print("passed 5 anchors,", boundary_count, "boundary comparisons,", frame_count, "rank comparisons")
    print("passed list-map preflight, 2 insert cases per candidate, monad/description counterexamples")
