"""Numeric array vocabulary and shape-preserving operation tests."""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun
from mojj.array_modifiers import Rank
from mojj.arrays import (
    ShapeReshape, Iota, RavelAppend, Stitch, Laminate, Gather, Head, Tail,
    Drop, Curtail, ReverseRotate, Transpose, Copy,
)


def ints(values: List[Int]) -> Noun:
    return Noun(values)


def shape(value: Noun, expected: List[Int]) raises:
    var dims = value.dims()
    assert_equal(len(dims), len(expected))
    assert_equal(value.rank, len(expected))
    for axis in range(len(dims)):
        assert_equal(dims[axis], expected[axis])


def array(value: Noun, dims: List[Int], atoms: List[Int]) raises:
    shape(value, dims)
    assert_equal(value.length(), len(atoms))
    for i in range(len(atoms)):
        assert_equal(value.at(i).as_int(), atoms[i])


def test_construction() raises:
    var matrix = Iota.monad(ints([2, 3]))
    array(matrix, [2, 3], [0, 1, 2, 3, 4, 5])
    array(ShapeReshape.monad(matrix), [2], [2, 3])
    array(Iota.monad(ints([-2, 3])), [2, 3], [3, 4, 5, 0, 1, 2])
    array(Iota.monad(ints([])), [], [0])
    array(Iota.monad(Noun(2.00000000000001)), [2], [0, 1])
    array(Iota.monad(ints([2, 2, 2, 2]).with_shape([2, 2])), [2, 2, 2], [0, 1, 2, 3, 0, 1, 2, 3])
    array(ShapeReshape.dyad(Noun(3), matrix), [3, 3], [0, 1, 2, 3, 4, 5, 0, 1, 2])
    array(ShapeReshape.dyad(ints([2, 2]), matrix), [2, 2, 3], [0, 1, 2, 3, 4, 5, 0, 1, 2, 3, 4, 5])
    array(ShapeReshape.dyad(ints([]), matrix), [3], [0, 1, 2])
    array(ShapeReshape.dyad(ints([2, 3]).with_shape([2, 1]), ints([4, 5, 6])), [2, 3], [4, 5, 0, 4, 5, 6])
    array(ShapeReshape.dyad(Noun(3), Iota.monad(ints([0, 0]))), [3, 0], [])
    array(RavelAppend.monad(matrix), [6], [0, 1, 2, 3, 4, 5])
    array(RavelAppend.dyad(Noun(9), matrix), [3, 3], [9, 9, 9, 0, 1, 2, 3, 4, 5])
    array(Stitch.monad(ints([1, 2, 3])), [3, 1], [1, 2, 3])
    array(Stitch.dyad(ints([1, 2]), ints([3, 4])), [2, 2], [1, 3, 2, 4])
    array(Laminate.monad(matrix), [1, 2, 3], [0, 1, 2, 3, 4, 5])
    array(Laminate.dyad(ints([1, 2]), ints([3, 4, 5])), [2, 3], [1, 2, 0, 3, 4, 5])
    var typed = RavelAppend.dyad(Noun(True), Noun(9007199254740993))
    array(typed, [2], [1, 9007199254740993])
    with assert_raises():
        _ = ShapeReshape.dyad(Noun(3), ints([]))
    with assert_raises():
        _ = ShapeReshape.dyad(ints([2, Int.MAX]), Noun(1))
    with assert_raises():
        _ = Iota.monad(Noun(Int.MIN))
    with assert_raises():
        _ = Iota.monad(Noun(Int.MAX))
    with assert_raises():
        _ = Iota.monad(Noun(2.5))


def same_atoms(actual: Noun, expected: Noun) raises:
    assert_true(actual.dtype == expected.dtype)
    shape(actual, expected.dims())
    assert_equal(actual.length(), expected.length())
    for i in range(expected.length()):
        if expected.is_float64():
            assert_equal(
                bitcast[DType.uint64](actual.at(i).as_float()),
                bitcast[DType.uint64](expected.at(i).as_float()),
            )
        elif expected.is_int():
            assert_equal(actual.at(i).as_int(), expected.at(i).as_int())
        else:
            assert_equal(actual.at(i).as_bool(), expected.at(i).as_bool())


def expanded_item(x: Noun, y: Noun) raises -> Noun:
    if x.is_scalar() and not y.is_scalar():
        return Laminate.monad(ShapeReshape.dyad(ShapeReshape.monad(y), x))
    return Laminate.monad(x)


def test_item_joins() raises:
    var nan = bitcast[DType.float64](UInt64(0x7ff8000000000012))
    var samples: List[Noun] = [
        Noun(True), Noun(9007199254740993), Noun(-0.0), Noun(nan),
        ints([8, 9]), Noun(List[Bool]([True, False])),
        Noun(List[Float64]([nan, -0.0, 0.0, 1.0])).with_shape([2, 2]),
        Iota.monad(ints([2, 3])), Iota.monad(ints([2, 1, 2])),
        Iota.monad(ints([2, 2, 3])), ints([]).with_shape([2, 0]),
        Noun(List[Bool]()).with_shape([2, 1, 0]),
    ]
    for i in range(len(samples)):
        for j in range(len(samples)):
            ref x = samples[i]
            ref y = samples[j]
            same_atoms(Stitch.dyad(x, y), Rank[RavelAppend, -1].dyad(x, y))
            same_atoms(
                Laminate.dyad(x, y),
                RavelAppend.dyad(expanded_item(x, y), expanded_item(y, x)),
            )
    # No prototype row may be allocated when there are no items.
    var empty = ints([]).with_shape([0, 1, Int.MAX])
    shape(Stitch.dyad(empty, empty), [0, 2, Int.MAX])
    shape(Laminate.dyad(Noun(False), empty), [2, 0, 1, Int.MAX])
    with assert_raises(contains="stitch requires agreeing leading item counts"):
        _ = Stitch.dyad(ints([1, 2]), ints([1]))
    # Independent expectations for row offsets, padding and scalar extension.
    var rows = Iota.monad(ints([2, 1, 2]))
    array(
        Stitch.dyad(ints([7, 8]), rows),
        [2, 2, 2], [7, 7, 0, 1, 8, 8, 2, 3],
    )
    array(
        Stitch.dyad(rows, ints([4, 5, 6, 7, 8, 9]).with_shape([2, 1, 3])),
        [2, 2, 3], [0, 1, 0, 4, 5, 6, 2, 3, 0, 7, 8, 9],
    )
    array(
        RavelAppend.dyad(ints([7, 8]), Iota.monad(ints([2, 1, 3]))),
        [3, 1, 3], [7, 8, 0, 0, 1, 2, 3, 4, 5],
    )
    array(
        Laminate.dyad(Iota.monad(ints([2, 2])), Noun(7)),
        [2, 2, 2], [0, 1, 2, 3, 7, 7, 7, 7],
    )


def test_slice_spans() raises:
    # Enumerate the retained source coordinates independently of the slice loop.
    var cube = Iota.monad(ints([2, 3, 4]))
    for i in range(-3, 4):
        for j in range(-4, 5):
            for k in range(-5, 6):
                var expected = List[Int]()
                for x in range(max(i, 0), 2 + min(i, 0)):
                    for y in range(max(j, 0), 3 + min(j, 0)):
                        for z in range(max(k, 0), 4 + min(k, 0)):
                            expected.append(12 * x + 4 * y + z)
                array(Drop.dyad(ints([i, j, k]), cube), [
                    max(0, 2 - abs(i)), max(0, 3 - abs(j)), max(0, 4 - abs(k)),
                ], expected)

    var payload = UInt64(0x7ff8000000000012)
    var source = Noun(List[Float64]([1.0, -0.0, bitcast[DType.float64](payload)]))
    var dropped = Drop.dyad(Noun(1), source)
    assert_equal(bitcast[DType.uint64](dropped.float_values[0]), UInt64(1) << 63)
    assert_equal(bitcast[DType.uint64](dropped.float_values[1]), payload)
    dropped.float_values[0] = 2.0
    assert_equal(bitcast[DType.uint64](source.float_values[1]), UInt64(1) << 63)
    var padded = Head.dyad(ints([-2, 3]), Noun(True))
    shape(padded, [2, 3])
    assert_equal(padded.as_bools(), [False, False, False, True, False, False])
    var huge = Noun(List[Bool]()).with_shape([Int.MAX, 2, 0])
    assert_equal(Head.dyad(ints([-1, -1, -1]), huge).as_bools(), [False])
    shape(Drop.dyad(ints([1, 0, 0]), huge), [Int.MAX - 1, 2, 0])
    shape(Drop.dyad(Noun(Int.MIN), huge), [0, 2, 0])
    shape(Drop.dyad(Noun(Int.MAX), huge), [0, 2, 0])
    shape(Drop.dyad(Noun(-1), huge), [Int.MAX - 1, 2, 0])
    shape(Drop.dyad(Noun(0), huge), [Int.MAX, 2, 0])
    shape(Drop.dyad(ints([0, 0]), Noun(True)), [1, 1])
    shape(Drop.dyad(ints([Int.MIN, Int.MAX]), Noun(True)), [0, 0])
    with assert_raises(contains="array extent exceeds Int64 range"):
        _ = Head.dyad(Noun(Int.MIN), cube)
    var bad_axis = cube.copy()
    bad_axis._dimensions[0] = -1
    with assert_raises(contains="shape axes must be nonnegative"):
        _ = Drop.dyad(Noun(Int.MIN), bad_axis)
    var malformed = cube.copy()
    _ = malformed.int_values.pop()
    with assert_raises(contains="malformed Int64 noun shape"):
        _ = Head.dyad(Noun(2), malformed)


def test_selection_and_transforms() raises:
    var matrix = Iota.monad(ints([2, 3]))
    array(Head.monad(matrix), [3], [0, 1, 2])
    array(Tail.monad(matrix), [3], [3, 4, 5])
    array(Head.monad(Iota.monad(ints([0, 2]))), [2], [0, 0])
    array(Tail.monad(Iota.monad(ints([0, 2, 2]))), [2, 2], [0, 0, 0, 0])
    array(Head.monad(Iota.monad(ints([3, 0, 2]))), [0, 2], [])
    var cube = Iota.monad(ints([3, 2, 2]))
    array(Head.monad(cube), [2, 2], [0, 1, 2, 3])
    var last = Tail.monad(cube)
    array(last, [2, 2], [8, 9, 10, 11])
    last.int_values[0] = -1
    assert_equal(cube.int_values[8], 8)
    var payload = UInt64(0xfff8000000000042)
    var pair = Noun(List[Float64]([-0.0, bitcast[DType.float64](payload)]))
    assert_equal(bitcast[DType.uint64](Head.monad(pair).float_value), UInt64(1) << 63)
    assert_equal(bitcast[DType.uint64](Tail.monad(pair).float_value), payload)
    var huge = ints([]).with_shape([0, Int.MAX])
    with assert_raises(contains="array storage byte count overflows Int"):
        _ = Tail.monad(huge)
    array(Head.dyad(ints([-3, 4]), matrix), [3, 4], [0, 0, 0, 0, 0, 1, 2, 0, 3, 4, 5, 0])
    array(Expr["_ 2 {. i.2 3"].value(), [2, 2], [0, 1, 3, 4])
    array(Drop.dyad(ints([1, -1]), Iota.monad(ints([3, 4]))), [2, 3], [4, 5, 6, 8, 9, 10])
    array(Drop.dyad(Noun(Int.MIN), matrix), [0, 3], [])
    array(Curtail.monad(matrix), [1, 3], [0, 1, 2])
    array(Gather.dyad(ints([2, 0, 2, -1]), Iota.monad(ints([3, 2]))), [4, 2], [4, 5, 0, 1, 4, 5, 4, 5])
    array(ReverseRotate.monad(matrix), [2, 3], [3, 4, 5, 0, 1, 2])
    array(ReverseRotate.dyad(ints([-1, 1]), matrix), [2, 3], [4, 5, 3, 1, 2, 0])
    array(Transpose.monad(matrix), [3, 2], [0, 3, 1, 4, 2, 5])
    array(Transpose.dyad(Noun(0), matrix), [3, 2], [0, 3, 1, 4, 2, 5])
    array(Transpose.dyad(Noun(-1), matrix), [2, 3], [0, 1, 2, 3, 4, 5])
    var mask: List[Bool] = [False, True]
    array(Copy.dyad(Noun(mask), matrix), [1, 3], [3, 4, 5])
    array(Copy.dyad(ints([2, 0, 1]), Iota.monad(ints([3, 2]))), [3, 2], [0, 1, 0, 1, 4, 5])
    array(Copy.dyad(Noun(0), matrix), [0, 3], [])
    with assert_raises():
        _ = Gather.dyad(Noun(-3), matrix)
    with assert_raises():
        _ = Copy.dyad(Noun(-1), matrix)
    with assert_raises():
        _ = Copy.dyad(ints([1, 0, 1]), matrix)
    with assert_raises():
        _ = Transpose.dyad(ints([0, 0]), matrix)
    with assert_raises():
        _ = Expr["laminate"].map([1.0, 2.0])


def main() raises:
    test_construction()
    test_item_joins()
    test_selection_and_transforms()
    test_slice_spans()
    print("PASS test_arrays")
