"""Exact native-oracle checks for the scoped ordered reduction definitions."""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_true

from mojj._verb_base import Verb
from mojj.arrays import Transpose
from mojj.nouns import Noun
from mojj.verbs import Insert, Plus, Minus, Times, Right
from models import list_definition, coordinate_definition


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


def oracle[Op: Verb](source: Noun, axis: Int = 0) raises -> Noun:
    if axis == 0 or source.rank == 0:
        return Insert[Op].monad(source)
    var other_axes = List[Int]()
    for i in range(source.rank):
        if i != axis:
            other_axes.append(i)
    return Insert[Op].monad(Transpose.dyad(Noun(other_axes), source))


def observe[Op: Verb, method: Int](source: Noun, axis: Int, mut value: Noun) -> String:
    try:
        comptime if method == 0:
            value = list_definition[Op](source, axis)
        elif method == 1:
            value = coordinate_definition[Op](source, axis)
        else:
            value = oracle[Op](source, axis)
    except err:
        return String(err)
    return ""


def compare[Op: Verb](source: Noun, axis: Int = 0, *, error: String = "") raises -> Noun:
    var native = Noun(0)
    var listed = Noun(0)
    var tabulated = Noun(0)
    var native_error = observe[Op, 2](source, axis, native)
    assert_equal(observe[Op, 0](source, axis, listed), native_error)
    assert_equal(observe[Op, 1](source, axis, tabulated), native_error)
    assert_equal(native_error, error)
    if not error:
        same(listed, native)
        same(tabulated, native)
    return native^


def anchors() raises:
    var matrix = Noun(List[Int]([0, 1, 2, 3, 4, 5])).with_shape([2, 3])
    same(compare[Plus](matrix), Noun(List[Int]([3, 5, 7])))
    same(compare[Plus](matrix, 1), Noun(List[Int]([3, 12])))
    same(compare[Minus](Noun(List[Int]([10, 3, 1]))), Noun(8))
    same(compare[Plus](Noun(List[Bool]()).with_shape([0, 2])), Noun(List[Int]([0, 0])))
    same(compare[Times](Noun(List[Bool]()).with_shape([0, 2])), Noun(List[Int]([1, 1])))
    same(compare[Plus](Noun(List[Bool]()).with_shape([2, 0])), Noun(List[Int]()))
    same(compare[Plus](Noun(List[Bool]()).with_shape([1, 0])), Noun(List[Bool]()))
    same(compare[Plus](Noun(List[Bool]()).with_shape([0, 0])), Noun(List[Int]()))
    _ = compare[Right](Noun(List[Bool]()).with_shape([0, 0]),
                       error="Insert identity is unsupported for this verb")
    _ = compare[Right](Noun(List[Int]()).with_shape([0, 2]),
                       error="Insert identity is unsupported for this verb")
    same(compare[Right](Noun(List[Bool]()).with_shape([2, 0])), Noun(List[Bool]()))
    same(compare[Plus](Noun(-0.0)), Noun(-0.0))
    same(compare[Plus](Noun(List[Float64]([-0.0]))), Noun(-0.0))


def grouping() raises:
    var floats = Noun(List[Float64]([1.0, 1e16, -1e16]))
    same(compare[Plus](floats), Noun(1.0))
    same(compare[Plus](floats.with_shape([3, 1])), Noun(List[Float64]([1.0])))
    same(Plus.dyad(Plus.dyad(floats.at(0), floats.at(1)), floats.at(2)), Noun(0.0))
    var integers = Noun(List[Int]([Int.MIN, Int.MAX, 1]))
    _ = compare[Plus](integers, error="Int overflow in addition")
    same(Plus.dyad(Plus.dyad(integers.at(0), integers.at(1)), integers.at(2)), Noun(0))
    same(compare[Plus](Noun(List[Int]([Int.MAX, 1, -1]))), Noun(Int.MAX))
    var ravel = Noun(List[Float64]([1.0, 1e16, -1e16, 1.0]))
    same(compare[Plus](ravel), Noun(1.0))
    var cells = compare[Plus](ravel.with_shape([2, 2]))
    same(compare[Plus](cells), Noun(0.0))
    print("grouping witnesses: Float64 right=1 left=0; checked Int right overflows left=0; ravel=1 repeated-leading=0")


def fixtures(dims: List[Int], mut total: Int) raises:
    var atoms = 1
    for extent in dims:
        atoms *= extent
    var ints = List[Int]()
    var floats = List[Float64]()
    var bools = List[Bool]()
    for i in range(atoms):
        ints.append(i % 5 - 2)
        floats.append(Float64(i % 5 - 2) / 2.0)
        bools.append(i % 3 != 0)
    for source in [Noun(ints).with_shape(dims), Noun(floats).with_shape(dims), Noun(bools).with_shape(dims)]:
        for axis in range(len(dims)):
            _ = compare[Plus](source, axis)
            _ = compare[Minus](source, axis)
            _ = compare[Times](source, axis)
            _ = compare[Right](source, axis, error="Insert identity is unsupported for this verb" if dims[axis] == 0 else "")
            total += 4


def main() raises:
    anchors()
    grouping()
    var total = 0
    for a in range(4):
        fixtures(List[Int]([a]), total)
        for b in range(4):
            fixtures(List[Int]([a, b]), total)
            for c in range(4):
                fixtures(List[Int]([a, b, c]), total)
    var floats = Noun(List[Float64]([
        -0.0, 0.0, bitcast[DType.float64](UInt64(0x7ff0000000000001)),
        bitcast[DType.float64](UInt64(0xfff8000000001234)),
        bitcast[DType.float64](UInt64(0x7ff0000000000000)),
        bitcast[DType.float64](UInt64(0xfff0000000000000))])).with_shape([2, 3])
    for axis in range(2):
        _ = compare[Plus](floats, axis)
        _ = compare[Minus](floats, axis)
        _ = compare[Times](floats, axis)
        _ = compare[Right](floats, axis)
        total += 4
    print("passed", total, "matched native-oracle cases; 13 anchors; grouping witnesses")
