"""Matched lowering/oracle cases, error sequencing and whole-frame promotion."""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_true

from mojj._atomic import AtomicKernel
from mojj._verb_base import Verb
from mojj.arrays import Transpose
from mojj.nouns import Noun, NounDType
from mojj.real_verbs import Logarithm
from mojj.verbs import Insert, Plus, Minus, Times, Right
from lowering import definition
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
    var controls = List[Int]()
    for i in range(source.rank):
        if i != axis:
            controls.append(i)
    return Insert[Op].monad(Transpose.dyad(Noun(controls), source))


def compare[Op: Verb](source: Noun, axis: Int = 0, *, error: String = "") raises -> Noun:
    var native = Noun(0)
    var lowered = Noun(0)
    var native_error: String = ""
    var lowered_error: String = ""
    try:
        native = oracle[Op](source, axis)
    except err:
        native_error = String(err)
    try:
        lowered = definition[Op](source, axis)
    except err:
        lowered_error = String(err)
    assert_equal(native_error, error)
    assert_equal(lowered_error, native_error)
    if not error:
        same(lowered, native)
    return native^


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


struct PromoteOnZero(AtomicKernel):
    """Synthetic promotion witness: checked addition except zero left forces Float64."""

    @staticmethod
    def describe() -> String:
        return "synthetic promote-on-zero"

    @staticmethod
    def dyad_dtype(x: NounDType, y: NounDType) -> NounDType:
        return NounDType.FLOAT64 if x == NounDType.FLOAT64 or y == NounDType.FLOAT64 else NounDType.INT

    @staticmethod
    def scalar_dyad(x: Noun, y: Noun) raises -> Noun:
        if x.as_float() == 0.0:
            return Noun(x.as_float() + y.as_float())
        return Plus.dyad(x, y)


def promotion() raises:
    var source = Noun(List[Int]([1, 0, Int.MAX, 0, 0, 1])).with_shape([3, 2])
    var expected = Noun(List[Float64]([Float64(Int.MAX), 1.0]))
    same(compare[PromoteOnZero](source), expected)
    # Reuse both actual baseline models without changing them.
    var list_error: String = ""
    var coordinate_error: String = ""
    try:
        _ = list_definition[PromoteOnZero](source)
    except err:
        list_error = String(err)
    try:
        _ = coordinate_definition[PromoteOnZero](source)
    except err:
        coordinate_error = String(err)
    assert_equal(list_error, "Int overflow in addition")
    assert_equal(coordinate_error, list_error)
    print("promotion witness: native/lowering Float64 success; both baseline scalar-lane models overflow")


def boundaries() raises:
    var matrix = Noun(List[Int]([0, 1, 2, 3, 4, 5])).with_shape([2, 3])
    same(compare[Plus](matrix), Noun(List[Int]([3, 5, 7])))
    same(compare[Plus](matrix, 1), Noun(List[Int]([3, 12])))
    same(compare[Minus](Noun(List[Int]([10, 3, 1]))), Noun(8))
    same(compare[Plus](Noun(List[Bool]()).with_shape([0, 2])), Noun(List[Int]([0, 0])))
    same(compare[Times](Noun(List[Bool]()).with_shape([0, 2])), Noun(List[Int]([1, 1])))
    same(compare[Plus](Noun(List[Bool]()).with_shape([2, 0])), Noun(List[Int]()))
    same(compare[Plus](Noun(List[Bool]()).with_shape([1, 0])), Noun(List[Bool]()))
    same(compare[Plus](Noun(List[Bool]()).with_shape([0, 0])), Noun(List[Int]()))
    _ = compare[Right](Noun(List[Bool]()).with_shape([0, 0]), error="Insert identity is unsupported for this verb")
    _ = compare[Right](Noun(List[Int]()).with_shape([0, 2]), error="Insert identity is unsupported for this verb")
    _ = compare[Right](Noun(List[Bool]()).with_shape([0, Int.MAX, 2]), error="shape atom count overflows Int")
    same(compare[Right](Noun(List[Bool]()).with_shape([2, 0])), Noun(List[Bool]()))
    same(compare[Plus](Noun(-0.0)), Noun(-0.0))
    same(compare[Plus](Noun(List[Float64]([-0.0]))), Noun(-0.0))
    same(compare[Plus](Noun(List[Float64]([1.0, 1e16, -1e16]))), Noun(1.0))
    same(compare[Plus](Noun(List[Float64]([1.0, 1e16, -1e16])).with_shape([3, 1])), Noun(List[Float64]([1.0])))
    _ = compare[Plus](Noun(List[Int]([Int.MIN, Int.MAX, 1])), error="Int overflow in addition")
    same(compare[Plus](Noun(List[Int]([Int.MAX, 1, -1]))), Noun(Int.MAX))
    var two_errors = Noun(List[Int]([-1, 2, 2, 0, 4, 0])).with_shape([3, 2])
    _ = compare[Logarithm](two_errors, error="Logarithm is undefined for two infinite logarithms")
    # Same logical rows read along a trailing axis, without transposing in the lowering.
    var trailing = Noun(List[Int]([-1, 2, 4, 2, 0, 0])).with_shape([2, 3])
    _ = compare[Logarithm](trailing, 1, error="Logarithm is undefined for two infinite logarithms")


def main() raises:
    boundaries()
    promotion()
    var total = 0
    for a in range(4):
        fixtures(List[Int]([a]), total)
        for b in range(4):
            fixtures(List[Int]([a, b]), total)
            for c in range(4):
                fixtures(List[Int]([a, b, c]), total)
    var special = Noun(List[Float64]([
        -0.0, 0.0, bitcast[DType.float64](UInt64(0x7ff0000000000001)),
        bitcast[DType.float64](UInt64(0xfff8000000001234)),
        bitcast[DType.float64](UInt64(0x7ff0000000000000)),
        bitcast[DType.float64](UInt64(0xfff0000000000000))])).with_shape([2, 3])
    for axis in range(2):
        _ = compare[Plus](special, axis)
        _ = compare[Minus](special, axis)
        _ = compare[Times](special, axis)
        _ = compare[Right](special, axis)
        total += 4
    print("passed", total, "native/lowering comparisons, 20 boundary cases, and promotion witness")
