"""Typed replay generated from copy-checked.mojj by copy-checked.py."""

from std.math import inf
from std.memory import bitcast
from std.sys import size_of
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun
from mojj._verb_base import Verb, WHOLE_NOUN_RANK
from mojj.array_modifiers import Rank
from mojj.arrays import Copy
from mojj.nouns import shape_size

from copy_checked_recipe import replay_copy_cell


struct ReplayedCopyCell(Verb):
    """Expose the staged recipe to the existing rank implementation for the experiment."""

    @staticmethod
    def monad(y: Noun) raises -> Noun:
        raise Error("copy cell replay requires two arguments")

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        return replay_copy_cell(x, y)

    @staticmethod
    def describe() -> String:
        return "replayed copy cell"

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK


comptime RankedCopy = Rank[ReplayedCopyCell, Int.MAX, 1, Int.MAX]


def same(actual: Noun, expected: Noun) raises:
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.dims(), expected.dims())
    if expected.is_scalar():
        if expected.is_int():
            assert_equal(actual.int_value, expected.int_value)
        elif expected.is_bool():
            assert_equal(actual.bool_value, expected.bool_value)
        else:
            assert_equal(bitcast[DType.uint64](actual.float_value),
                         bitcast[DType.uint64](expected.float_value))
    elif expected.is_int():
        assert_equal(actual.int_values, expected.int_values)
    elif expected.is_bool():
        assert_equal(actual.bool_values, expected.bool_values)
    else:
        assert_equal(len(actual.float_values), len(expected.float_values))
        for index in range(expected.length()):
            assert_equal(bitcast[DType.uint64](actual.float_values[index]),
                         bitcast[DType.uint64](expected.float_values[index]))


def check(controls: Noun, source: Noun, succeeds: Bool = True) raises:
    if succeeds:
        same(RankedCopy.dyad(controls, source), Copy.dyad(controls, source))
    else:
        with assert_raises():
            _ = Copy.dyad(controls, source)
        with assert_raises():
            _ = RankedCopy.dyad(controls, source)


def sources(dims: List[Int]) raises -> List[Noun]:
    var ints = [Int.MIN, 9_007_199_254_740_993, -9_007_199_254_740_993, Int.MAX]
    var float_bits: List[UInt64] = [
        UInt64(0x8000000000000000), UInt64(0), UInt64(0x7ff8000000001234),
        UInt64(0xfff8000000004321), UInt64(0x7ff0000000001234),
        UInt64(0x7ff0000000000000), UInt64(0xfff0000000000000), UInt64(1),
    ]
    var int_values = List[Int]()
    var float_values = List[Float64]()
    var bool_values = List[Bool]()
    for index in range(shape_size(dims)):
        int_values.append(ints[index % len(ints)])
        float_values.append(bitcast[DType.float64](float_bits[index % len(float_bits)]))
        bool_values.append(index % 2 == 0)
    return [Noun(int_values^).with_shape(dims), Noun(float_values^).with_shape(dims),
            Noun(bool_values^).with_shape(dims)]


def sweep(dims: List[Int]) raises -> Int:
    var finite_checks = 0
    for source in sources(dims):
        for count in [Noun(0), Noun(1), Noun(3), Noun(False), Noun(True),
                      Noun(-0.0), Noun(2.000000000000001)]:
            check(count, source)
            finite_checks += 1
        for count in [Noun(-1), Noun(-2.000000000000001), Noun(0.5),
                      Noun(inf[DType.float64]()), Noun(-inf[DType.float64]()),
                      Noun(bitcast[DType.float64](UInt64(0x7ff8000000001234)))]:
            check(count, source, False)
            finite_checks += 1
        for length in range(4):
            var cases = 1
            for _ in range(length):
                cases *= 3
            for pattern in range(cases):
                var ints = List[Int]()
                var bools = List[Bool]()
                var floats = List[Float64]()
                var digits = pattern
                for _ in range(length):
                    var count = digits % 3
                    digits //= 3
                    ints.append(count)
                    bools.append(count != 0)
                    floats.append(Float64(count) if count < 2 else 2.000000000000001)
                var succeeds = source.is_scalar() or length == dims[0]
                check(Noun(ints^), source, succeeds)
                check(Noun(bools^), source, succeeds)
                check(Noun(floats^), source, succeeds)
                finite_checks += 3
    return finite_checks


def shapes(prefix: List[Int], remaining: Int) raises -> Int:
    if remaining == 0:
        return sweep(prefix)
    var checks = 0
    for extent in range(3):
        var dims = prefix.copy()
        dims.append(extent)
        checks += shapes(dims, remaining - 1)
    return checks


def boundaries() raises:
    var pair = Noun(List[Int]([10, 20]))
    check(Noun(List[Int]([-1, 2])), pair, False)
    check(Noun(List[Float64]([0.5, 2.0])), pair, False)
    var framed_counts = Noun(List[Int]([2, 1, 0, 1]))
    check(framed_counts.with_shape([2, 2]), pair)
    var padded = RankedCopy.dyad(framed_counts.with_shape([2, 2]), pair)
    same(padded, Noun(List[Int]([10, 10, 20, 20, 0, 0])).with_shape([2, 3]))
    check(framed_counts.with_shape([2, 1, 2]), pair)
    check(Noun(List[Float64]()).with_shape([2, 0, 2]), pair)
    check(Noun(List[Float64]()).with_shape([0, 3]), pair, False)
    check(Noun(List[Int]([2, -1])).with_shape([1, 2]), pair, False)

    for empty in [Noun(List[Int]()), Noun(List[Float64]()), Noun(List[Bool]())]:
        check(Noun(Int.MAX), empty.with_shape([0, Int.MAX, Int.MAX]))
        check(Noun(2), empty.with_shape([2, 0, Int.MAX]))
        check(Noun(Int.MAX), empty.with_shape([1, 0]))
        check(Noun(0), empty.with_shape([Int.MAX, 0]))
        check(Noun(Int.MAX), empty.with_shape([2, 0]), False)
        check(Noun(List[Int]([Int.MAX, 1])), empty.with_shape([2, 0]), False)
        check(Noun(Int.MIN), empty.with_shape([0, 2]), False)
        check(Noun(Float64(Int.MAX)), empty.with_shape([0, 2]), False)
        # Pin the count conversion on both sides of a large halfway value.
        var zero_width_row = empty.with_shape([1, 0])
        var even_lower = Noun(20_000_000_000_000.5)
        var odd_lower = Noun(20_000_000_000_001.5)
        check(even_lower, zero_width_row)
        check(odd_lower, zero_width_row)
        same(RankedCopy.dyad(even_lower, zero_width_row), empty.with_shape([20_000_000_000_000, 0]))
        same(RankedCopy.dyad(odd_lower, zero_width_row), empty.with_shape([20_000_000_000_002, 0]))
        var largest_float_count = Int.MAX - 1023
        check(Noun(Float64(largest_float_count)), zero_width_row)
        same(RankedCopy.dyad(Noun(Float64(largest_float_count)), zero_width_row),
             empty.with_shape([largest_float_count, 0]))
    check(Noun(Int.MAX), Noun(7), False)
    check(Noun(Int.MAX // 2), Noun(List[Int]([1, 2, 3, 4])).with_shape([2, 2]), False)

    # Native copy's byte-count check for this Bool output permits the shape.
    # Calling it would attempt an enormous real allocation.
    var too_many_sites = Int.MAX // size_of[Int]() + 1
    assert_true(too_many_sites <= Int.MAX // size_of[Bool]())
    with assert_raises(contains="array storage byte count overflows Int"):
        _ = RankedCopy.dyad(Noun(List[Int]([too_many_sites, 0])), Noun(List[Bool]([True, False])))

    with assert_raises(contains="copy counts must be nonnegative"):
        _ = Copy.dyad(Noun(-1), pair)
    with assert_raises(contains="shape axes must be nonnegative"):
        _ = RankedCopy.dyad(Noun(-1), pair)


def replay_mean(controls: Noun, source: Noun) raises -> Noun:
    var numerator = Expr["plus insert"].dyad(controls, source)
    return Expr["divide"].dyad(numerator, RankedCopy.dyad(controls, source))


def means() raises:
    var pair = Noun(List[Int]([4, 8]))
    for controls in [Noun(True), Noun(1.0), Noun(List[Int]([1, 1]))]:
        same(replay_mean(controls, pair), Expr["mean"].dyad(controls, pair))
    for count in [Noun(0), Noun(1), Noun(2)]:
        same(replay_mean(count, Noun(-0.0)), Expr["mean"].dyad(count, Noun(-0.0)))
    for controls in [Noun(-1), Noun(0.5), Noun(List[Int]([1])), Noun(List[Int]([0, 0])), Noun(2)]:
        with assert_raises():
            _ = Expr["mean"].dyad(controls, pair)
        with assert_raises():
            _ = replay_mean(controls, pair)


def main() raises:
    assert_equal(RankedCopy.left_rank(), Copy.left_rank())
    assert_equal(RankedCopy.right_rank(), Copy.right_rank())
    var finite_checks = 0
    for rank in range(5):
        finite_checks += shapes(List[Int](), rank)
    assert_equal(finite_checks, 48_279)
    print("Direct cell comparisons:", finite_checks)
    boundaries()
    print("Rank-lift, scalar/matched-vector admissions, diagnostic and extreme-shape controls passed")
    means()
    print("Mean dyad controls: 6 matching results, 5 matching rejections")
