"""Oracle comparisons and small matched execution-cost measurements."""

from std.collections import List
from std.math import inf, nan
from std.memory import bitcast
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

from mojj._verb_base import Verb
from mojj.array_modifiers import Rank
from mojj.arrays import Iota, Take
from mojj.nouns import Noun
from mojj.verbs import Insert
from lowering import SpanCell
from models import ReferenceCell
from run import same, observe, compare

comptime Lowered = Rank[SpanCell, Int.MAX, 1, Int.MAX]
comptime Lists = Rank[ReferenceCell[False], Int.MAX, 1, Int.MAX]
comptime Coordinates = Rank[ReferenceCell[True], Int.MAX, 1, Int.MAX]


def sweep(source: Noun, prefix: List[Int], mut total: Int, mut accepted: Int) raises:
    total += 1
    accepted += Int(compare[Lowered, Coordinates](Noun(prefix), source))
    if len(prefix) < 3:
        for count in range(-4, 5):
            var next_counts = prefix.copy()
            next_counts.append(count)
            sweep(source, next_counts, total, accepted)


def boundaries(matrix: Noun) raises:
    for counts in [Noun(True), Noun(List[Bool]([True, False])), Noun(-0.0),
                   Noun(1.0 - 1.0 / 35184372088832.0),
                   Noun(inf[DType.float64]()), Noun(-inf[DType.float64]()),
                   Noun(List[Float64]([-inf[DType.float64](), inf[DType.float64]()]))]:
        assert_true(compare[Lowered, Coordinates](counts, matrix))
    for value in [0.5, nan[DType.float64](), Float64(Int.MAX)]:
        assert_true(not compare[Lowered, Coordinates](Noun(value), matrix,
                            expected_error="take/drop requires an integer within Int64 range"))
    assert_true(not compare[Lowered, Coordinates](Noun(Int.MIN), matrix,
                            expected_error="array extent exceeds Int64 range"))
    assert_true(not compare[Lowered, Coordinates](Noun(List[Float64]([nan[DType.float64](), 0.0, 0.0])), matrix,
                            expected_error="take/drop count has too many axes"))
    assert_true(not compare[Lowered, Coordinates](Noun(List[Float64]([Float64(Int.MIN), 0.5])), matrix,
                            expected_error="take/drop requires an integer within Int64 range"))
    assert_true(not compare[Lowered, Coordinates](Noun(Int.MAX), Noun(1),
                            expected_error="array storage byte count overflows Int"))
    assert_true(not compare[Lowered, Coordinates](Noun(List[Int]([Int.MAX, 2])), Noun(False),
                            expected_error="shape atom count overflows Int"))
    var huge = Noun(List[Bool]()).with_shape([Int.MAX, 2, 0])
    assert_true(compare[Lowered, Coordinates](Noun(List[Int]([-1, -1, -1])), huge))
    same(Lowered.dyad(Noun(List[Int]([-1, -1, -1])), huge),
         Noun(List[Bool]([False])).with_shape([1, 1, 1]))
    assert_true(compare[Lowered, Coordinates](Noun(0), huge))
    assert_true(compare[Lowered, Coordinates](Noun(-inf[DType.float64]()), huge))
    assert_true(not compare[Lowered, Coordinates](Noun(Int.MIN), huge,
                            expected_error="array extent exceeds Int64 range"))
    var dims = List[Int](length=65, fill=1)
    dims[0] = 0
    dims[1] = Int.MAX
    dims[2] = 2
    assert_true(compare[Lowered, Coordinates](Noun(0), Noun(List[Bool]()).with_shape(dims)))


def modifiers(matrix: Noun) raises:
    comptime L = Rank[SpanCell, Int.MAX, 1, 2]
    comptime C = Rank[ReferenceCell[True], Int.MAX, 1, 2]
    comptime O = Rank[Take, Int.MAX, 1, 2]
    var counts = Noun(List[Int]([1, -3])).with_shape([2, 1])
    assert_true(compare[Lowered, Coordinates](counts, matrix))
    var source = Iota.monad(Noun(List[Int]([2, 2, 3])))
    assert_true(compare[L, C, O](counts, source))
    assert_true(compare[L, C, O](counts, source.with_shape([2, 1, 2, 3])))
    assert_true(not compare[L, C, O](counts, source.with_shape([3, 2, 2]),
                                    expected_error="rank frame agreement failed"))
    for width in range(1, 3):
        assert_true(compare[Lowered, Coordinates](Noun(List[Int]()).with_shape([0, width]), matrix))
    assert_true(not compare[Lowered, Coordinates](Noun(List[Int]()).with_shape([0, 3]), matrix,
                            expected_error="take/drop count has too many axes"))
    same(Insert[Lowered].monad(Noun(List[Int]([2, 7])).with_shape([2, 1])), Noun(List[Int]([7, 0])))


def anchors() raises:
    same(Lowered.dyad(Noun(4), Noun(List[Int]([10, 20]))), Noun(List[Int]([10, 20, 0, 0])))
    same(Lowered.dyad(Noun(-4), Noun(List[Int]([10, 20]))), Noun(List[Int]([0, 0, 10, 20])))
    same(Lowered.dyad(Noun(List[Int]([-3, 4])), Iota.monad(Noun(List[Int]([2, 3])))),
         Noun(List[Int]([0, 0, 0, 0, 0, 1, 2, 0, 3, 4, 5, 0])).with_shape([3, 4]))
    same(Lowered.dyad(Noun(List[Int]([2, -3])), Noun(7)),
         Noun(List[Int]([0, 0, 7, 0, 0, 0])).with_shape([2, 3]))
    same(Lowered.dyad(Noun(2), Noun(List[Bool]()).with_shape([0, 2])),
         Noun(List[Bool](length=4, fill=False)).with_shape([2, 2]))
    same(Lowered.dyad(Noun(-3), Noun(-0.0)), Noun(List[Float64]([0.0, 0.0, -0.0])))
    same(Lowered.dyad(Noun(List[Int]()), Noun(7)), Noun(7))


def timed[Op: Verb](counts: Noun, source: Noun) raises -> Int:
    var started = perf_counter_ns()
    var sink = 0
    for i in range(7):
        var result = Op.dyad(counts, source)
        sink += result.at(result.length() // 2 + i).as_int()
    assert_true(sink > 0)
    return Int(perf_counter_ns() - started) // 7


def benchmark(counts: Noun, source: Noun) raises:
    assert_true(compare[Lowered, Lists](counts, source))
    assert_true(compare[Lowered, Coordinates](counts, source))
    print("counts", counts.at(0).as_int(), counts.at(1).as_int(), "; ns/call: list coordinate span native; 7 calls per batch")
    for batch in range(4):
        var times = List[Int](length=4, fill=0)
        for position in range(4):
            var choice = (batch + position) % 4
            if choice == 0:
                times[choice] = timed[Lists](counts, source)
            elif choice == 1:
                times[choice] = timed[Coordinates](counts, source)
            elif choice == 2:
                times[choice] = timed[Lowered](counts, source)
            else:
                times[choice] = timed[Take](counts, source)
        print(times[0], times[1], times[2], times[3])


def main() raises:
    anchors()
    var matrix = Iota.monad(Noun(List[Int]([2, 3])))
    var floats = Noun(List[Float64]([-0.0, 0.0, bitcast[DType.float64](UInt64(0x7ff0000000000001)),
                                    bitcast[DType.float64](UInt64(0xfff8000000001234)),
                                    inf[DType.float64](), -inf[DType.float64]()])).with_shape([3, 1, 2])
    var total = 0
    var accepted = 0
    for source in [Noun(-0.0), Noun(Int.MIN), Noun(List[Int]([Int.MIN, Int.MAX])), matrix.copy(), floats^,
                   Noun(List[Bool]([True, False, True, True])).with_shape([2, 2]),
                   Noun(List[Bool]()).with_shape([2, 0, 3]), Noun(List[Float64]())]:
        sweep(source, List[Int](), total, accepted)
    boundaries(matrix)
    modifiers(matrix)
    print("span take sweep:", total, "cases,", accepted, "accepted,", total - accepted, "rejected")
    print("passed 7 anchors, 20 boundary cases, 7 frame cases and 1 insertion case")
    var source = Iota.monad(Noun(List[Int]([128, 256])))
    benchmark(Noun(List[Int]([96, -192])), source)
    benchmark(Noun(List[Int]([-160, 320])), source)
