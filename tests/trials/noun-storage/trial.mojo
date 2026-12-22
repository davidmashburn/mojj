"""Compare validated conversions and time only length dispatch on owned nouns."""

from std.benchmark import keep
from std.math import inf
from std.memory import bitcast
from std.sys import size_of
from std.testing import assert_equal, assert_raises, assert_true
from std.time import perf_counter_ns
from mojj.arrays import RavelAppend
from mojj.nouns import Noun, NounDType
from storage import Packed, pack


def check(x: Noun) raises:
    var packed = pack(x)
    assert_true(packed.dtype() == x.dtype)
    assert_equal(packed.length(), x.length())
    var y = packed.unpack()
    assert_true(y.dtype == x.dtype)
    assert_equal(y.rank, x.rank)
    assert_equal(y.dims(), x.dims())
    assert_equal(y.length(), x.length())
    for i in range(x.length()):
        if x.is_float64():
            assert_equal(
                bitcast[DType.uint64](y.at(i).as_float()),
                bitcast[DType.uint64](x.at(i).as_float()),
            )
        elif x.is_int():
            assert_equal(y.at(i).as_int(), x.at(i).as_int())
        else:
            assert_equal(y.at(i).as_bool(), x.at(i).as_bool())


def values() raises:
    var nan = bitcast[DType.float64](UInt64(0x7FF8000000000042))
    check(Noun(Int.MIN))
    check(Noun(True))
    check(Noun(-0.0))
    check(Noun(nan))
    check(Noun(List[Bool]([False, True])))
    check(Noun(List[Int]([Int.MAX, Int.MIN])).with_shape([1, 2]))
    var infinity = inf[DType.float64]()
    check(Noun(List[Float64]([nan, -0.0, infinity, -infinity])).with_shape([2, 1, 2]))
    check(Noun(List[Int]()))
    check(Noun(List[Float64]()).with_shape([2, 0, 3]))
    check(Noun(List[Bool]()).with_shape([Int.MAX, 2, 0]))

    var source = Noun(List[Int]([9007199254740993])).with_shape([1, 1])
    var original = pack(source)
    source.int_values[0] = 0
    source.set_shape([1])
    var restored = original.unpack()
    assert_equal(restored.dims(), [1, 1])
    assert_equal(restored.int_values[0], 9007199254740993)
    restored.int_values[0] = -1
    assert_equal(original.unpack().int_values[0], 9007199254740993)

    var ints = RavelAppend.dyad(pack(Noun(True)).unpack(), pack(Noun(9007199254740993)).unpack())
    assert_equal(ints.as_ints(), [1, 9007199254740993])
    check(ints)
    var floats = RavelAppend.dyad(pack(Noun(7)).unpack(), pack(Noun(0.5)).unpack())
    assert_true(floats.is_float64())
    assert_equal(floats.as_floats(), [7.0, 0.5])
    check(floats)


def malformed() raises:
    var bad = Noun(1)
    bad.rank = -1
    with assert_raises(contains="malformed Int64 noun rank"):
        _ = pack(bad)
    bad = Noun(1)
    bad.int_values.append(1)
    with assert_raises(contains="malformed Int64 noun storage"):
        _ = pack(bad)
    bad = Noun(List[Bool]())
    bad.float_values.append(1.0)
    with assert_raises(contains="malformed Bool noun storage"):
        _ = pack(bad)
    bad = Noun(List[Float64]([0.0]))
    bad._dimensions = [1]
    with assert_raises(contains="malformed Float64 noun shape"):
        _ = pack(bad)
    bad.rank = 2
    with assert_raises(contains="malformed Float64 noun shape"):
        _ = pack(bad)
    bad._dimensions = [2, 1]
    with assert_raises(contains="malformed Float64 noun shape"):
        _ = pack(bad)
    bad._dimensions = [0, -1]
    with assert_raises(contains="shape axes must be nonnegative"):
        _ = pack(bad)
    bad._dimensions = [Int.MAX, 2]
    with assert_raises(contains="shape atom count overflows Int"):
        _ = pack(bad)
    bad = Noun(False)
    bad.dtype = NounDType(-1)
    with assert_raises(contains="numpy kernel requires a Bool noun"):
        _ = pack(bad)

    var scalar = pack(Noun(True))
    scalar.rank = 1
    with assert_raises(contains="payload disagrees with scalar rank"):
        _ = scalar.unpack()
    var empty = pack(Noun(List[Int]()))
    empty.rank = 0
    with assert_raises(contains="payload disagrees with scalar rank"):
        _ = empty.unpack()
    empty.rank = 2
    empty.dimensions = [2, 1]
    with assert_raises(contains="malformed Int64 noun shape"):
        _ = empty.unpack()


comptime REPEATS = 20000


@no_inline
def scan[packed: Bool](base: List[Noun], candidate: List[Packed], index: Int) -> Int:
    comptime if packed:
        return candidate[index].length()
    else:
        return base[index].length()


def time_scan[packed: Bool](base: List[Noun], candidate: List[Packed], expected: Int) raises -> Float64:
    var count = 0
    var start = perf_counter_ns()
    for i in range(REPEATS * len(base)):
        keep(base.unsafe_ptr())
        keep(candidate.unsafe_ptr())
        count += scan[packed](base, candidate, i % len(base))
    var elapsed = perf_counter_ns() - start
    assert_equal(count, expected * REPEATS)
    return Float64(elapsed) / Float64(REPEATS * len(base))


@no_inline
def round_trip(source: Noun) raises -> Int:
    var packed = pack(source)
    keep(packed.payload[List[Float64]].unsafe_ptr())
    var result = packed.unpack()
    keep(result.float_values.unsafe_ptr())
    return result.length()


def time_conversion(source: Noun) raises -> Float64:
    comptime COPIES = 1000
    var count = 0
    var start = perf_counter_ns()
    for _ in range(COPIES):
        keep(source.float_values.unsafe_ptr())
        count += round_trip(source)
    var elapsed = perf_counter_ns() - start
    assert_equal(count, COPIES * source.length())
    return Float64(elapsed) / COPIES


def main() raises:
    values()
    malformed()
    print("inline bytes (Noun, Packed)", size_of[Noun](), size_of[Packed]())
    print("vector size, Noun ns/length, Packed ns/length, Float64 ns/roundtrip")
    for n in [5, 4096]:
        var floats = Noun(List[Float64](length=n, fill=0.5))
        var base = List[Noun]()
        base.append(Noun(1))
        base.append(Noun(List[Bool](length=n, fill=True)))
        base.append(Noun(0.5))
        base.append(Noun(List[Int](length=n, fill=1)))
        base.append(Noun(False))
        base.append(floats.copy())
        base.append(Noun(List[Int]()).with_shape([0, 3]))
        var candidate = List[Packed]()
        for i in range(len(base)):
            candidate.append(pack(base[i]))
        var expected = 3 + 3 * n
        for pair in range(8):
            var a: Float64
            var b: Float64
            if pair % 2 == 0:
                a = time_scan[False](base, candidate, expected)
                b = time_scan[True](base, candidate, expected)
            else:
                b = time_scan[True](base, candidate, expected)
                a = time_scan[False](base, candidate, expected)
            var conversion = time_conversion(floats)
            if pair:
                print(n, a, b, conversion)
