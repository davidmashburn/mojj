"""Public append-insert witnesses for scalar-lane versus whole-cell folds."""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_true

from mojj import Expr
from mojj.arrays import RavelAppend, Transpose
from mojj.nouns import Noun
from mojj.verbs import Insert
from models import list_definition, coordinate_definition
from lowering import definition


struct Candidate:
    comptime NATIVE = 0
    comptime LIST = 1
    comptime COORDINATE = 2
    comptime LOWERING = 3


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


def native(source: Noun, axis: Int) raises -> Noun:
    if axis == 0 or source.rank == 0:
        return Insert[RavelAppend].monad(source)
    var controls = List[Int]()
    for i in range(source.rank):
        if i != axis:
            controls.append(i)
    return Insert[RavelAppend].monad(Transpose.dyad(Noun(controls), source))


def observe[kind: Int](source: Noun, axis: Int, mut result: Noun) -> String:
    try:
        comptime if kind == Candidate.NATIVE:
            result = native(source, axis)
        elif kind == Candidate.LIST:
            result = list_definition[RavelAppend](source, axis)
        elif kind == Candidate.COORDINATE:
            result = coordinate_definition[RavelAppend](source, axis)
        else:
            result = definition[RavelAppend](source, axis)
    except err:
        return String(err)
    return ""


def accepted(name: String, source: Noun, expected: Noun, lane_expected: Noun,
             *, axis: Int = 0, lane_error: String = "") raises:
    var native_value = Noun(0)
    var lowered = Noun(0)
    var listed = Noun(0)
    var coordinated = Noun(0)
    assert_equal(observe[Candidate.NATIVE](source, axis, native_value), "")
    assert_equal(observe[Candidate.LOWERING](source, axis, lowered), "")
    same(native_value, expected)
    same(lowered, expected)
    assert_equal(observe[Candidate.LIST](source, axis, listed), lane_error)
    assert_equal(observe[Candidate.COORDINATE](source, axis, coordinated), lane_error)
    if not lane_error:
        same(listed, lane_expected)
        same(coordinated, lane_expected)
    print(name, "native/lowering:", expected.describe())
    if lane_error:
        print("  both lanes:", lane_error)
    else:
        print("  both lanes:", lane_expected.describe())


def rejected(name: String, source: Noun) raises:
    var result = Noun(0)
    var expected = "Insert identity is unsupported for this verb"
    assert_equal(observe[Candidate.NATIVE](source, 0, result), expected)
    assert_equal(observe[Candidate.LIST](source, 0, result), expected)
    assert_equal(observe[Candidate.COORDINATE](source, 0, result), expected)
    assert_equal(observe[Candidate.LOWERING](source, 0, result), expected)
    print(name, "all four:", expected)


def main() raises:
    var scalar_required = "atomic verb must return a scalar per cell"
    var matrix = Noun(List[Int]([0, 1, 2, 3, 4, 5])).with_shape([2, 3])
    var flat = Noun(List[Int]([0, 1, 2, 3, 4, 5]))
    accepted("matrix (2,3), axis0", matrix, flat, Noun(0), lane_error=scalar_required)
    accepted("vector (3), axis0", Noun(List[Int]([10, 20, 30])),
             Noun(List[Int]([10, 20, 30])), Noun(0), lane_error=scalar_required)
    accepted("matrix (2,3), axis1", matrix, Noun(List[Int]([0, 3, 1, 4, 2, 5])),
             Noun(0), axis=1, lane_error=scalar_required)
    accepted("singleton (1,3)", Noun(List[Int]([0, 1, 2])).with_shape([1, 3]),
             Noun(List[Int]([0, 1, 2])), Noun(List[Int]([0, 1, 2])))
    accepted("singleton vector", Noun(List[Int]([7])), Noun(7), Noun(7))
    accepted("scalar", Noun(-0.0), Noun(-0.0), Noun(-0.0))
    accepted("empty frame (2,0)", Noun(List[Int]()).with_shape([2, 0]),
             Noun(List[Int]()), Noun(List[Int]()))
    accepted("empty shaped cells (3,2,0)", Noun(List[Bool]()).with_shape([3, 2, 0]),
             Noun(List[Bool]()).with_shape([6, 0]), Noun(List[Bool]()).with_shape([2, 0]))
    accepted("singleton empty cell (1,2,0)", Noun(List[Bool]()).with_shape([1, 2, 0]),
             Noun(List[Bool]()).with_shape([2, 0]), Noun(List[Bool]()).with_shape([2, 0]))
    accepted("Bool matrix", Noun(List[Bool]([True, False, False, True])).with_shape([2, 2]),
             Noun(List[Bool]([True, False, False, True])), Noun(0), lane_error=scalar_required)
    var special = Noun(List[Float64]([-0.0, bitcast[DType.float64](UInt64(0x7ff0000000000001)),
                                     0.0, bitcast[DType.float64](UInt64(0xfff8000000001234))]))
    accepted("Float64 payload matrix", special.with_shape([2, 2]), special, Noun(0),
             lane_error=scalar_required)
    rejected("empty reduced axis (0,3)", Noun(List[Int]()).with_shape([0, 3]))
    rejected("empty reduced axis (0,0)", Noun(List[Bool]()).with_shape([0, 0]))
    same(Expr["append insert i.2 3"].value(), flat)
    print("passed 13 four-way fixtures and 1 public append-insert phrase")
