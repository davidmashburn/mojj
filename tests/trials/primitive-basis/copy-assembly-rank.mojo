"""Exact and metadata-only controls for rectangular rank assembly.

Run with pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/copy-assembly-rank.mojo
"""
from std.collections import List
from std.memory import bitcast
from std.sys import size_of
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun
from mojj.arrays import Copy, Iota
from mojj.nouns import shape_size
from mojj.verbs import Tally


# Expanded aliases from copy-assembly-rank.mojj.
comptime BLOCKS = "((left reshape (laminate of right))) rank 0 _1"
comptime DIRECT = "((((times insert) of (2 bind take) of shape) append ((2 bind drop) of shape)) reshape ravel) of (((left reshape (laminate of right))) rank 0 _1)"


def same(actual: Noun, expected: Noun) raises:
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.length(), expected.length())
    assert_equal(actual.bool_values, expected.bool_values)
    assert_equal(actual.int_values, expected.int_values)
    for i in range(len(expected.float_values)):
        assert_equal(
            bitcast[DType.uint64](actual.float_values[i]),
            bitcast[DType.uint64](expected.float_values[i]),
        )


def check(controls: Noun, source: Noun) raises:
    var expected = Copy.dyad(controls, source)
    same(Expr[DIRECT].dyad(controls, source), expected)
    same(Tally.dyad(controls, source), expected)


def uniform_cells() raises:
    for n in range(1, 5):
        for pattern in range(1 << n):
            var atoms = List[Bool]()
            for i in range(n):
                atoms.append(Bool((pattern >> i) & 1))
            var source = Noun(atoms)
            for k in range(4):
                check(Noun(k), source)
                check(Noun(List[Int](length=n, fill=k)), source)

    var exact_ints = Noun(List[Int]([9007199254740993, Int.MIN, Int.MAX, -7]))
    var float_bits: List[UInt64] = [
        0x8000000000000000, 0x0000000000000000, 0x7FF8000000001234,
        0xFFF0000000000001, 0x7FF0000000000000, 0xFFF0000000000000,
        0x0000000000000001, 0xFFF8000000005678,
    ]
    var floats = List[Float64]()
    for i in range(len(float_bits)):
        floats.append(bitcast[DType.float64](float_bits[i]))
    var matrix = Noun(floats).with_shape([2, 4])
    var tensor = matrix.with_shape([2, 2, 2])
    check(Noun(2), exact_ints)
    check(Noun(2.000000000000001), matrix)
    check(Noun(List[Float64]([2.0, 2.000000000000001])), matrix)
    check(Noun(List[Bool]([True, True])), tensor)
    check(Noun(0), tensor)
    var empty_wide_rows = Noun(List[Int]()).with_shape([2, 0, Int.MAX])
    check(Noun(3), empty_wide_rows)
    check(Noun(2.000000000000001), empty_wide_rows)
    check(Noun(List[Bool]()), Noun(List[Float64]()).with_shape([0, 2]))


def lost_counts() raises:
    var source = Noun(List[Bool]([False, True, False]))
    var a = Noun(List[Int]([1, 2, 0]))
    var b = Noun(List[Int]([0, 2, 1]))
    var rectangle = Noun(List[Bool]([False, False, True, True, False, False]))
    rectangle.set_shape([3, 2])
    same(Expr[BLOCKS].dyad(a, source), rectangle)
    same(Expr[BLOCKS].dyad(b, source), rectangle)
    same(Copy.dyad(a, source), Noun(List[Bool]([False, True, True])))
    same(Copy.dyad(b, source), Noun(List[Bool]([True, True, False])))
    same(Expr[DIRECT].dyad(a, source), Noun(List[Bool]([
        False, False, True, True, False, False,
    ])))


def size_boundaries() raises:
    var k = Int.MAX // size_of[Int]() // 2 + 1
    var m = 2 * k
    assert_true(m > Int.MAX // size_of[Int]())
    assert_true(m <= Int.MAX // size_of[Bool]())
    with assert_raises(contains="array storage byte count overflows Int"):
        _ = Iota.monad(Noun(m))

    # Exercise the same extents with zero atom storage.
    var empty_rows = Noun(List[Bool]()).with_shape([2, 0])
    var controls = Noun(List[Int]([k, k]))
    assert_equal(Expr[BLOCKS].dyad(controls, empty_rows).dims(),
                 List[Int]([2, k, 0]))
    assert_equal(Expr[DIRECT].dyad(controls, empty_rows).dims(),
                 List[Int]([m, 0]))
    check(controls, empty_rows)

    # Symbolic rectangle of two Bool rows for [wide_count, 0].
    # Evaluate its shape guard only, before any actual large allocation.
    var wide_count = Int.MAX // 2 + 1
    assert_true(wide_count <= Int.MAX // size_of[Bool]())
    with assert_raises(contains="shape atom count overflows Int"):
        _ = shape_size(List[Int]([2, wide_count]))

    # For an empty leading frame, rank evaluates its operand on a prototype.
    # Native copy returns before a nonempty Float64 cell would be needed.
    var no_items = Noun(List[Float64]())
    same(Copy.dyad(Noun(Int.MAX), no_items), no_items)
    with assert_raises(contains="array storage byte count overflows Int"):
        _ = Expr[DIRECT].dyad(Noun(Int.MAX), no_items)

    # Zero in the tail permits the rectangle, but the collapsed leading
    # extent must still fit Int64.
    assert_equal(Expr[BLOCKS].dyad(Noun(Int.MAX), empty_rows).dims(),
                 List[Int]([2, Int.MAX, 0]))
    with assert_raises(contains="Int overflow in multiplication"):
        _ = Expr[DIRECT].dyad(Noun(Int.MAX), empty_rows)
    with assert_raises(contains="copy result exceeds Int64 range"):
        _ = Copy.dyad(Noun(Int.MAX), empty_rows)


def main() raises:
    uniform_cells()
    lost_counts()
    size_boundaries()
    print("copy assembly rank: 249 uniform/metadata cases, padding collision, and bounds passed")
