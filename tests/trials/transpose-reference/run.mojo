"""Compare exact values and diagnostics with Mojj. Run from repository root."""

from std.collections import List
from std.math import inf, nan
from std.memory import bitcast
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

from mojj._verb_base import Verb
from mojj.array_modifiers import Rank
from mojj.arrays import Iota, Transpose
from mojj.nouns import Noun
from mojj.verbs import Insert
from models import ReferenceCell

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


def observe[Op: Verb](axes: Noun, source: Noun, mut value: Noun) -> String:
    try:
        value = Op.dyad(axes, source)
    except err:
        return String(err)
    return ""


def compare[L: Verb = Lists, C: Verb = Coordinates, O: Verb = Transpose](
    axes: Noun, source: Noun, *, expected_error: String = ""
) raises -> Bool:
    var native = Noun(0)
    var listed = Noun(0)
    var tabulated = Noun(0)
    var error = observe[O](axes, source, native)
    assert_equal(observe[L](axes, source, listed), error)
    assert_equal(observe[C](axes, source, tabulated), error)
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
        for axis in range(-source.rank - 1, source.rank + 1):
            var next_axes = prefix.copy()
            next_axes.append(axis)
            sweep(source, next_axes, total, accepted)


def ordered_subsets(source: Noun, used: List[Bool], mut axes: List[Int], mut total: Int) raises:
    assert_true(compare(Noun(axes), source))
    total += 1
    for axis in range(len(used)):
        if not used[axis]:
            var next_used = used.copy()
            next_used[axis] = True
            axes.append(axis - source.rank if len(axes) % 2 == 0 else axis)
            ordered_subsets(source, next_used, axes, total)
            _ = axes.pop()


def anchors(matrix: Noun) raises:
    var axes = Noun(0)
    var expected = Noun(List[Int]([0, 3, 1, 4, 2, 5])).with_shape([3, 2])
    var empty = Noun(List[Bool]()).with_shape([0, 2])
    var empty_out = Noun(List[Bool]()).with_shape([2, 0])
    for result in [Lists.dyad(axes, matrix), Coordinates.dyad(axes, matrix), Transpose.dyad(axes, matrix)]:
        same(result, expected)
    for result in [Lists.dyad(axes, expected), Coordinates.dyad(axes, expected), Transpose.dyad(axes, expected)]:
        same(result, matrix)
    for result in [Lists.dyad(axes, empty), Coordinates.dyad(axes, empty), Transpose.dyad(axes, empty)]:
        same(result, empty_out)

    var cube = Iota.monad(Noun(List[Int]([2, 3, 4])))
    var partial = Noun(List[Int]([-1, 0]))
    assert_true(compare(partial, cube))
    var moved = Coordinates.dyad(partial, cube)
    assert_equal(moved.dims(), [3, 4, 2])
    assert_equal(moved.at((1 * 4 + 2) * 2 + 0).as_int(), 6)


def boundaries(matrix: Noun) raises:
    for axes in [Noun(True), Noun(List[Bool]([True, False])), Noun(-0.0),
                 Noun(1.0 - 1.0 / 35184372088832.0)]:
        assert_true(compare(axes, matrix))
    for value in [0.5, inf[DType.float64](), nan[DType.float64](), Float64(Int.MAX)]:
        assert_true(not compare(Noun(value), matrix, expected_error="transpose requires an integer within Int64 range"))
    for axes in [Noun(List[Float64]([9.0, 0.5])), Noun(List[Float64]([0.0, 0.0, 0.5]))]:
        assert_true(not compare(axes, matrix, expected_error="transpose requires an integer within Int64 range"))
    var bad_source = matrix.copy()
    bad_source.bool_values.append(True)
    var bad_axes = Noun(False)
    bad_axes.int_values.append(0)
    assert_true(not compare(bad_axes, matrix, expected_error="malformed Bool noun storage"))
    assert_true(not compare(bad_axes, bad_source, expected_error="malformed Int64 noun storage"))
    var dims = List[Int](length=65, fill=1)
    dims[0] = 0
    dims[1] = Int.MAX
    dims[2] = 2
    var huge = Noun(List[Bool]()).with_shape(dims)
    assert_true(compare(Noun(0), huge))
    assert_true(not compare(Noun(List[Int]([0, -65])), huge,
                            expected_error="transpose axes must be distinct and in range"))
    assert_true(compare(Noun(List[Int]([-1, 0])), Iota.monad(Noun(List[Int]([2, 3, 4, 2])))))


def frames(matrix: Noun) raises:
    comptime L = Rank[ReferenceCell[False], Int.MAX, 1, 2]
    comptime C = Rank[ReferenceCell[True], Int.MAX, 1, 2]
    comptime O = Rank[Transpose, Int.MAX, 1, 2]
    var axes = Noun(List[Int]([0, 1])).with_shape([2, 1])
    assert_true(compare(axes, matrix))
    var source = Iota.monad(Noun(List[Int]([2, 2, 3])))
    assert_true(compare[L, C, O](axes, source))
    assert_true(compare[L, C, O](axes, source.with_shape([2, 1, 2, 3])))
    assert_true(not compare[L, C, O](axes, source.with_shape([3, 2, 2]), expected_error="rank frame agreement failed"))
    var empty = Noun(List[Bool]()).with_shape([0, 2])
    assert_true(compare(axes, empty))
    same(Coordinates.dyad(axes, empty), Noun(List[Bool](length=8, fill=False)).with_shape([2, 2, 2]))
    assert_true(compare(Noun(List[Int]()).with_shape([0, 1]), matrix))
    assert_true(not compare(Noun(List[Int]()).with_shape([0, 2]), matrix,
                            expected_error="transpose axes must be distinct and in range"))


def insertion[Op: Verb]() raises:
    # Two singleton rows. The first row selects axis zero of the second.
    var rows = Noun(List[Int]([0, 17])).with_shape([2, 1])
    same(Insert[Op].monad(rows), Noun(List[Int]([17])))
    var diagnostic: String = ""
    try:
        _ = Insert[Op].monad(Noun(List[Int]()))
    except err:
        diagnostic = String(err)
    assert_equal(diagnostic, "Insert identity is unsupported for this verb")


def timed[Op: Verb](axes: Noun, source: Noun) raises -> Int:
    var started = perf_counter_ns()
    var sink = 0
    for i in range(7):
        var result = Op.dyad(axes, source)
        sink += result.at(i).as_int()
    var elapsed = Int(perf_counter_ns() - started)
    assert_true(sink > 0)
    return elapsed // 7


def main() raises:
    var matrix = Iota.monad(Noun(List[Int]([2, 3])))
    anchors(matrix)
    var floats = Noun(List[Float64]([-0.0, 0.0, bitcast[DType.float64](UInt64(0x7ff0000000000001)),
                                    bitcast[DType.float64](UInt64(0xfff8000000001234)),
                                    inf[DType.float64](), -inf[DType.float64]()])).with_shape([3, 1, 2])
    var total = 0
    var accepted = 0
    for y in [Noun(-0.0), Noun(List[Int]([Int.MIN, Int.MAX])), matrix.copy(), floats^,
              Noun(List[Bool]([True, False, True, True])).with_shape([2, 2]),
              Noun(List[Bool]()).with_shape([2, 0, 3])]:
        sweep(y, List[Int](), total, accepted)
    var subsets = 0
    var axes = List[Int]()
    var rank_five = Iota.monad(Noun(List[Int]([2, 3, 1, 4, 2])))
    ordered_subsets(rank_five, List[Bool](length=5, fill=False), axes, subsets)
    assert_equal(subsets, 326)
    print(subsets, "rank-five ordered subsets accepted bit-for-bit")
    boundaries(matrix)
    frames(matrix)
    insertion[Lists]()
    insertion[Coordinates]()
    insertion[Transpose]()
    print("signed-control sweep:", total, "cases,", accepted, "accepted,", total - accepted, "rejected")
    print("passed 4 anchors, 15 boundary cases, 7 frame cases, 2 insert cases")
    var middle = Noun(1)
    var volume = Iota.monad(Noun(List[Int]([32, 32, 32])))
    assert_true(compare(middle, volume))
    print("ns/call: list coordinate native; 7 calls per batch")
    for batch in range(3):
        var l: Int
        var c: Int
        var n: Int
        if batch == 0:
            l = timed[Lists](middle, volume)
            c = timed[Coordinates](middle, volume)
            n = timed[Transpose](middle, volume)
        elif batch == 1:
            c = timed[Coordinates](middle, volume)
            n = timed[Transpose](middle, volume)
            l = timed[Lists](middle, volume)
        else:
            n = timed[Transpose](middle, volume)
            l = timed[Lists](middle, volume)
            c = timed[Coordinates](middle, volume)
        print(l, c, n)
