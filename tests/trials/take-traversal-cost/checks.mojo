"""Matched 2x2 traversal/storage oracle sweep and narrow-row cost probe."""

from std.collections import List
from std.math import inf
from std.memory import bitcast
from std.testing import assert_true
from std.time import perf_counter_ns

from mojj._verb_base import Verb
from mojj.array_modifiers import Rank
from mojj.arrays import Iota
from mojj.nouns import Noun
from candidates import TraversalCell
from run import compare

comptime AtomBoxed = Rank[TraversalCell[False, False], Int.MAX, 1, Int.MAX]
comptime AtomTyped = Rank[TraversalCell[False, True], Int.MAX, 1, Int.MAX]
comptime SpanBoxed = Rank[TraversalCell[True, False], Int.MAX, 1, Int.MAX]
comptime SpanTyped = Rank[TraversalCell[True, True], Int.MAX, 1, Int.MAX]


def check(control: Noun, source: Noun) raises -> Bool:
    var accepted = compare[AtomBoxed, SpanBoxed](control, source)
    assert_true(compare[AtomTyped, SpanTyped](control, source) == accepted)
    return accepted


def sweep(source: Noun, prefix: List[Int], mut total: Int, mut accepted: Int) raises:
    total += 1
    accepted += Int(check(Noun(prefix), source))
    if len(prefix) < 3:
        for count in range(-4, 5):
            var next_counts = prefix.copy()
            next_counts.append(count)
            sweep(source, next_counts, total, accepted)


def timed[Op: Verb](control: Noun, source: Noun) raises -> Int:
    var started = perf_counter_ns()
    var sink = 0
    for i in range(7):
        var result = Op.dyad(control, source)
        sink += result.at(result.length() // 2 + i).as_int()
    assert_true(sink > 0)
    return Int(perf_counter_ns() - started) // 7


def benchmark(control: Noun, source: Noun) raises:
    assert_true(check(control, source))
    print("counts", control.at(0).as_int(), control.at(1).as_int(), "; ns/call: atom-boxed atom-typed span-boxed span-typed")
    for batch in range(4):
        var times = List[Int](length=4, fill=0)
        for position in range(4):
            var choice = (position + batch) % 4
            if choice == 0:
                times[choice] = timed[AtomBoxed](control, source)
            elif choice == 1:
                times[choice] = timed[AtomTyped](control, source)
            elif choice == 2:
                times[choice] = timed[SpanBoxed](control, source)
            else:
                times[choice] = timed[SpanTyped](control, source)
        print(times[0], times[1], times[2], times[3])


def main() raises:
    var floats = Noun(List[Float64]([-0.0, 0.0, bitcast[DType.float64](UInt64(0x7ff0000000000001)),
                                    bitcast[DType.float64](UInt64(0xfff8000000001234)),
                                    inf[DType.float64](), -inf[DType.float64]()])).with_shape([3, 1, 2])
    var total = 0
    var accepted = 0
    for source in [Noun(-0.0), Noun(Int.MIN), Noun(List[Int]([Int.MIN, Int.MAX])),
                   Iota.monad(Noun(List[Int]([2, 3]))), floats^,
                   Noun(List[Bool]([True, False, True, True])).with_shape([2, 2]),
                   Noun(List[Bool]()).with_shape([2, 0, 3]), Noun(List[Float64]())]:
        sweep(source, List[Int](), total, accepted)
    assert_true(check(Noun(List[Int]([-1, -1, -1])), Noun(List[Bool]()).with_shape([Int.MAX, 2, 0])))
    assert_true(check(Noun(0), Noun(List[Bool]()).with_shape([Int.MAX, 2, 0])))
    assert_true(check(Noun(List[Float64]([-inf[DType.float64](), inf[DType.float64]()])),
                      Iota.monad(Noun(List[Int]([2, 3])))))
    print("2x2 take sweep:", total, "cases,", accepted, "accepted,", total - accepted, "rejected; all four variants")
    var source = Iota.monad(Noun(List[Int]([128, 256])))
    benchmark(Noun(List[Int]([96, -192])), source)
    benchmark(Noun(List[Int]([-160, 320])), source)
    benchmark(Noun(List[Int]([96, -1])), source)
