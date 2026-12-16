"""Run exact lowerings checks, then bounded wall-clock samples."""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

from mojj._verb_base import Verb
from mojj.arrays import Copy, Iota
from mojj.nouns import Noun
from lowerings import Candidate, Mode


def same(actual: Noun, expected: Noun) raises:
    assert_equal(actual.dims(), expected.dims())
    assert_true(actual.dtype == expected.dtype)
    for i in range(expected.length()):
        if expected.is_float64():
            assert_equal(bitcast[DType.uint64](actual.at(i).as_float()),
                         bitcast[DType.uint64](expected.at(i).as_float()))
        elif expected.is_bool():
            assert_equal(actual.at(i).as_bool(), expected.at(i).as_bool())
        else:
            assert_equal(actual.at(i).as_int(), expected.at(i).as_int())


def observe[Op: Verb](counts: Noun, source: Noun, mut output: Noun) -> String:
    try:
        output = Op.dyad(counts, source)
    except err:
        return String(err)
    return ""


def compare_one[mode: Int](counts: Noun, source: Noun, expected: Noun, error: String) raises:
    var output = Noun(0)
    assert_equal(observe[Candidate[mode]](counts, source, output), error)
    if not error:
        same(output, expected)


def compare(counts: Noun, source: Noun) raises:
    var expected = Noun(0)
    var error = observe[Copy](counts, source, expected)
    compare_one[Mode.EXPANSION](counts, source, expected, error)
    compare_one[Mode.UPPER_BOUND](counts, source, expected, error)
    compare_one[Mode.CURSOR](counts, source, expected, error)
    compare_one[Mode.FORWARD](counts, source, expected, error)


def sweep(source: Noun, prefix: List[Int], mut total: Int) raises:
    compare(Noun(prefix), source)
    total += 1
    if len(prefix) < 3:
        for count in range(-1, 4):
            var next_counts = prefix.copy()
            next_counts.append(count)
            sweep(source, next_counts, total)


def timed[mode: Int](counts: Noun, source: Noun) raises -> Int:
    var started = perf_counter_ns()
    var sink = 0
    for _ in range(9):
        var result = Candidate[mode].dyad(counts, source)
        sink += result.length() + result.rank
        if result.length() > 0:
            sink += result.at(result.length() - 1).as_int()
    var elapsed = Int(perf_counter_ns() - started)
    assert_true(sink > 0)
    return elapsed // 9


def bench(name: String, counts: Noun, source: Noun) raises:
    compare(counts, source)
    # Warm every candidate once; rotate order across the three batches.
    _ = timed[Mode.EXPANSION](counts, source)
    _ = timed[Mode.UPPER_BOUND](counts, source)
    _ = timed[Mode.CURSOR](counts, source)
    _ = timed[Mode.FORWARD](counts, source)
    _ = timed[Mode.NATIVE](counts, source)
    print(name, "ns/call; expansion upper-bound cursor forward native; 9 calls/batch")
    for batch in range(3):
        var values = List[Int](length=5, fill=0)
        if batch == 0:
            values[0] = timed[Mode.EXPANSION](counts, source)
            values[1] = timed[Mode.UPPER_BOUND](counts, source)
            values[2] = timed[Mode.CURSOR](counts, source)
            values[3] = timed[Mode.FORWARD](counts, source)
            values[4] = timed[Mode.NATIVE](counts, source)
        elif batch == 1:
            values[2] = timed[Mode.CURSOR](counts, source)
            values[3] = timed[Mode.FORWARD](counts, source)
            values[4] = timed[Mode.NATIVE](counts, source)
            values[0] = timed[Mode.EXPANSION](counts, source)
            values[1] = timed[Mode.UPPER_BOUND](counts, source)
        else:
            values[4] = timed[Mode.NATIVE](counts, source)
            values[0] = timed[Mode.EXPANSION](counts, source)
            values[1] = timed[Mode.UPPER_BOUND](counts, source)
            values[2] = timed[Mode.CURSOR](counts, source)
            values[3] = timed[Mode.FORWARD](counts, source)
        print(values[0], values[1], values[2], values[3], values[4])


def main() raises:
    var total = 0
    for source in [Noun(7), Iota.monad(Noun(List[Int]([3, 2]))),
        Noun(List[Bool]([False, True, True])),
        Noun(List[Float64]([-0.0, bitcast[DType.float64](UInt64(0x7ff0000000000001)),
                          bitcast[DType.float64](UInt64(0xfff8000000001234))])),
        Noun(List[Int]()).with_shape([3, 0, 2]), Noun(List[Bool]())]:
        sweep(source, List[Int](), total)
        for count in range(-1, 4):
            compare(Noun(count), source)
            total += 1
    compare(Noun(List[Int]([0, 0, 0, 2, 0, 0, 1, 0])), Iota.monad(Noun(8)))
    total += 1
    print("passed", total, "exact value/error cases across four lowerings")
    var sparse = List[Int](length=512, fill=0)
    for i in range(0, 512, 64):
        sparse[i] = 1
    bench("sparse-512x1", Noun(sparse), Iota.monad(Noun(List[Int]([512, 1]))))
    bench("expanded-128x1", Noun(List[Int](length=128, fill=32)), Iota.monad(Noun(List[Int]([128, 1]))))
    var wide = List[Int](length=128, fill=0)
    for i in range(0, 128, 2):
        wide[i] = 2
    bench("wide-128x128", Noun(wide), Iota.monad(Noun(List[Int]([128, 128]))))
    bench("scalar-count-256x4", Noun(4), Iota.monad(Noun(List[Int]([256, 4]))))
    var extended = List[Int](length=512, fill=0)
    for i in range(0, 512, 64):
        extended[i] = 32
    bench("scalar-source-512", Noun(extended), Noun(7))
    bench("empty-huge-leading", Noun(1), Noun(List[Bool]()).with_shape([Int.MAX, 0, 2]))
