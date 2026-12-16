"""Finite exact comparison with sequential production transpose and signed take."""

from std.collections import List
from std.math import inf, nan
from std.memory import bitcast
from std.sys import size_of
from std.testing import assert_equal, assert_true

from mojj._atomic import _empty
from mojj.arrays import Iota
from mojj.nouns import Noun
from fusion import fused, sequential


def same(actual: Noun, expected: Noun) raises:
    assert_equal(actual.dims(), expected.dims())
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.length(), expected.length())
    for i in range(expected.length()):
        if expected.is_float64():
            assert_equal(bitcast[DType.uint64](actual.at(i).as_float()),
                         bitcast[DType.uint64](expected.at(i).as_float()))
        elif expected.is_int():
            assert_equal(actual.at(i).as_int(), expected.at(i).as_int())
        else:
            assert_equal(actual.at(i).as_bool(), expected.at(i).as_bool())


def observe[fusion: Bool](axes: Noun, control: Noun, source: Noun, mut output: Noun) -> String:
    try:
        comptime if fusion:
            output = fused(axes, control, source)
        else:
            output = sequential(axes, control, source)
    except err:
        return String(err)
    return ""


def compare(axes: Noun, control: Noun, source: Noun, expected_error: String = "") raises -> Bool:
    var native = Noun(0)
    var tabulated = Noun(0)
    var error = observe[False](axes, control, source, native)
    assert_equal(observe[True](axes, control, source, tabulated), error)
    if expected_error:
        assert_equal(error, expected_error)
    if error:
        return False
    same(tabulated, native)
    return True


def anchors() raises:
    var matrix = Iota.monad(Noun(List[Int]([2, 3])))
    var axes = Noun(0)
    var counts = Noun(List[Int]([-4, 3]))
    var expected = Noun(List[Int]([0, 0, 0, 0, 3, 0, 1, 4, 0, 2, 5, 0])).with_shape([4, 3])
    same(fused(axes, counts, matrix), expected)
    same(sequential(axes, counts, matrix), expected)

    # Invalid intermediate transpose; a final-domain-only tabulator could
    # silently return this well-typed empty without evaluating any atom rule.
    var empty_counts = Noun(List[Int]([0, 2]))
    var unchecked = _empty(matrix.dtype).with_shape([0, 2])
    assert_equal(unchecked.length(), 0)
    assert_true(not compare(Noun(List[Int]([0, 0])), empty_counts, matrix,
                            "transpose axes must be distinct and in range"))
    assert_true(compare(axes, empty_counts, matrix))
    print("PASS invalid intermediate transpose still rejects an empty final domain")

    # No intermediate/source atom exists, but the final domain has six atoms.
    for empty in [Noun(List[Bool]()), Noun(List[Int]()), Noun(List[Float64]())]:
        var source = empty.with_shape([0, 2])
        var fill_counts = Noun(List[Float64]([-3.0, 2.0]))
        assert_true(compare(axes, fill_counts, source))
        var filled = fused(axes, fill_counts, source)
        assert_equal(filled.dims(), [3, 2])
        assert_true(filled.dtype == source.dtype)
        for i in range(filled.length()):
            if filled.is_float64():
                assert_equal(bitcast[DType.uint64](filled.at(i).as_float()), UInt64(0))
            elif filled.is_int():
                assert_equal(filled.at(i).as_int(), 0)
            else:
                assert_equal(filled.at(i).as_bool(), False)
    print("PASS nonempty typed fill from an empty transpose (Bool, Int, Float64)")

    var floats = List[Float64]([0.0, -0.0,
        bitcast[DType.float64](UInt64(0x7ff8000000000042)),
        bitcast[DType.float64](UInt64(0xfff8000000000099)),
        inf[DType.float64](), -inf[DType.float64]()])
    var source = Noun(floats).with_shape([2, 3])
    var float_expected = Noun(List[Float64]([
        0.0, 0.0, 0.0, floats[0], floats[3], 0.0,
        floats[1], floats[4], 0.0, floats[2], floats[5], 0.0])).with_shape([4, 3])
    same(fused(axes, counts, source), float_expected)
    same(sequential(axes, counts, source), float_expected)
    print("PASS copied signed zeros, NaN payloads/signs and infinities retain bits; fill is +0")


def boundaries() raises:
    var matrix = Iota.monad(Noun(List[Int]([2, 3])))
    var empty_counts = Noun(List[Int]([0, 2]))
    for axes in [Noun(9), Noun(List[Int]([0, -2]))]:
        assert_true(not compare(axes, empty_counts, matrix,
                                "transpose axes must be distinct and in range"))
    for axes in [Noun(0.5), Noun(List[Float64]([9.0, 0.5]))]:
        assert_true(not compare(axes, empty_counts, matrix,
                                "transpose requires an integer within Int64 range"))
    assert_true(not compare(Noun(0.5), Noun(Int.MIN), matrix,
                            "transpose requires an integer within Int64 range"))
    assert_true(not compare(Noun(0), Noun(List[Float64]([0.5, 1.0, 1.0])), matrix,
                            "take/drop count has too many axes"))
    assert_true(not compare(Noun(0), Noun(List[Float64]([Float64(Int.MIN), 0.5])), matrix,
                            "take/drop requires an integer within Int64 range"))
    assert_true(not compare(Noun(0), Noun(Int.MIN), matrix,
                            "array extent exceeds Int64 range"))
    for control in [Noun(inf[DType.float64]()), Noun(-inf[DType.float64]()), Noun(-0.0),
                    Noun(1.0 - 1.0 / 35184372088832.0), Noun(True)]:
        assert_true(compare(Noun(0), control, matrix))
    assert_true(not compare(Noun(0), Noun(nan[DType.float64]()), matrix,
                            "take/drop requires an integer within Int64 range"))

    var empty = Noun(List[Float64]()).with_shape([0, 1])
    assert_true(not compare(Noun(0), Noun(List[Int]([Int.MAX, 2])), empty,
                            "shape atom count overflows Int"))
    assert_true(not compare(Noun(0), Noun(List[Int]([Int.MAX // size_of[Float64]() + 1, 1])), empty,
                            "array storage byte count overflows Int"))
    assert_true(compare(Noun(0), Noun(List[Int]([0, Int.MAX])), empty))

    # Bounds must be checked before a Horner prefix can overflow on huge
    # sibling dimensions; the zero axis guarantees that every pick is fill.
    var huge_empty = Noun(List[Bool]()).with_shape([0, Int.MAX, 2])
    var one = Noun(List[Int]([-1, -1, -1]))
    assert_true(compare(Noun(0), one, huge_empty))
    same(fused(Noun(0), one, huge_empty), Noun(List[Bool]([False])).with_shape([1, 1, 1]))

    var bad_source = matrix.copy()
    bad_source.bool_values.append(True)
    assert_true(not compare(Noun(9), empty_counts, bad_source, "malformed Int64 noun storage"))
    var bad_axes = Noun(False)
    bad_axes.int_values.append(0)
    assert_true(not compare(bad_axes, empty_counts, matrix, "malformed Bool noun storage"))
    print("PASS conversion order, infinities, shape/byte overflow, huge empty bounds and storage admission")


def count_sweep(axes: Noun, source: Noun, prefix: List[Int], mut total: Int, mut accepted: Int) raises:
    total += 1
    accepted += Int(compare(axes, Noun(prefix), source))
    var limit = 3 if source.is_scalar() else min(3, source.rank + 1)
    if len(prefix) < limit:
        for count in [-4, -1, 0, 1, 4]:
            var next_counts = prefix.copy()
            next_counts.append(count)
            count_sweep(axes, source, next_counts, total, accepted)


def axis_sweep(source: Noun, used: List[Bool], mut axes: List[Int], mut total: Int, mut accepted: Int) raises:
    count_sweep(Noun(axes), source, List[Int](), total, accepted)
    for axis in range(len(used)):
        if not used[axis]:
            var next_used = used.copy()
            next_used[axis] = True
            axes.append(axis - source.rank if len(axes) % 2 == 0 else axis)
            axis_sweep(source, next_used, axes, total, accepted)
            _ = axes.pop()


def main() raises:
    anchors()
    boundaries()
    var total = 0
    var accepted = 0
    var sources: List[Noun] = [
        Noun(7), Noun(-0.0),
        Noun(List[Int]([Int.MIN, Int.MAX, 9007199254740993, -9007199254740993])).with_shape([2, 2]),
        Noun(List[Float64]([0.0, -0.0, bitcast[DType.float64](UInt64(0x7ff8000000000042)),
            bitcast[DType.float64](UInt64(0xfff8000000000099)), inf[DType.float64](), -inf[DType.float64]()])).with_shape([2, 3]),
        Noun(List[Bool]([True, False, True, True])).with_shape([2, 2]),
        Iota.monad(Noun(List[Int]([2, 1, 2]))),
        Noun(List[Bool]()).with_shape([0, 2]), Noun(List[Float64]())]
    for index in range(len(sources)):
        var source = sources[index].copy()
        var axes = List[Int]()
        axis_sweep(source, List[Bool](length=source.rank, fill=False), axes, total, accepted)
    print("PASS sweep:", total, "cases;", accepted, "accepted bit-exact;", total - accepted, "matching diagnostics")
