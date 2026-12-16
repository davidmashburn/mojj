"""Matched dyadic signed-take definitions. Production take is an oracle only."""

from std.collections import List
from std.math import isinf
from std.sys import size_of

from mojj._atomic import _empty
from mojj._verb_base import Verb, WHOLE_NOUN_RANK
from mojj.arrays import _append_atom, _integer_control
from mojj.nouns import Noun, NounDType, VECTOR_RANK, shape_size


def take_counts(control: Noun, source: Noun) raises -> List[Int]:
    # Axis admission precedes conversion; conversion precedes magnitudes.
    if not source.is_scalar() and control.length() > source.rank:
        raise Error("take/drop count has too many axes")
    var counts = List[Int]()
    for i in range(control.length()):
        var atom = control.at(i)
        if atom.is_float64() and isinf(atom.as_float()):
            var extent = 1 if source.is_scalar() else source.axis_length(i)
            counts.append(extent if atom.as_float() > 0 else -extent)
        else:
            counts.append(_integer_control(atom, "take/drop"))
    return counts^


def result_shape(shape: List[Int], counts: List[Int]) raises -> List[Int]:
    var dims = shape.copy()
    for i in range(len(counts)):
        if counts[i] == Int.MIN:
            raise Error("array extent exceeds Int64 range")
        dims[i] = abs(counts[i])
    return dims^


def start_offsets(shape: List[Int], counts: List[Int], dims: List[Int]) -> List[Int]:
    var offsets = List[Int](length=len(shape), fill=0)
    for i in range(len(counts)):
        if counts[i] < 0:
            offsets[i] = shape[i] - dims[i]
    return offsets^


def output_size(dims: List[Int], source: Noun) raises -> Int:
    var atoms = shape_size(dims)
    var width = size_of[Bool]()
    if source.is_int():
        width = size_of[Int]()
    elif source.is_float64():
        width = size_of[Float64]()
    if atoms > Int.MAX // width:
        raise Error("array storage byte count overflows Int")
    return atoms


def zero(source: Noun) -> Noun:
    if source.dtype == NounDType.FLOAT64:
        return Noun(0.0)
    elif source.dtype == NounDType.INT:
        return Noun(0)
    return Noun(False)


def list_definition(source: Noun, shape: List[Int], dims: List[Int], offsets: List[Int]) raises -> Noun:
    var atoms = output_size(dims, source)
    var result = _empty(source.dtype)
    if atoms > 0:
        if source.length() == 0:
            for _ in range(atoms):
                _append_atom(result, zero(source))
        else:
            if atoms > Int.MAX // size_of[Int]():
                raise Error("list of source offsets exceeds Int byte range")
            # Expand the row-major offset list. -1 denotes a fill atom.
            var addresses: List[Int] = [0]
            for axis in range(len(dims)):
                var expanded = List[Int](capacity=len(addresses) * dims[axis])
                for base in addresses:
                    for digit in range(dims[axis]):
                        var original = digit + offsets[axis]
                        if base < 0 or original < 0 or original >= shape[axis]:
                            expanded.append(-1)
                        else:
                            expanded.append(base * shape[axis] + original)
                addresses = expanded^
            for address in addresses:
                if address < 0:
                    _append_atom(result, zero(source))
                else:
                    _append_atom(result, source.at(address))
    result.set_shape(dims)
    return result^


def coordinate_pick(source: Noun, shape: List[Int], coordinate: List[Int]) raises -> Noun:
    # Bounds precede address arithmetic, including when a later axis is zero.
    for i in range(len(shape)):
        if coordinate[i] < 0 or coordinate[i] >= shape[i]:
            return zero(source)
    var address = 0
    for i in range(len(shape)):
        address = address * shape[i] + coordinate[i]
    return source.at(address)


def coordinate_definition(source: Noun, shape: List[Int], dims: List[Int], offsets: List[Int]) raises -> Noun:
    var atoms = output_size(dims, source)
    var result = _empty(source.dtype)
    var coordinate = List[Int](length=len(dims), fill=0)
    var original = coordinate.copy()
    # Typed tabulation does not evaluate an atom rule on an empty result domain.
    for _ in range(atoms):
        for i in range(len(dims)):
            original[i] = coordinate[i] + offsets[i]
        _append_atom(result, coordinate_pick(source, shape, original))
        for axis in range(len(dims) - 1, -1, -1):
            coordinate[axis] += 1
            if coordinate[axis] < dims[axis]:
                break
            coordinate[axis] = 0
    result.set_shape(dims)
    return result^


struct ReferenceCell[coordinates: Bool](Verb):
    @staticmethod
    def dyad(control: Noun, source: Noun) raises -> Noun:
        var counts = take_counts(control, source)
        var shape = source.dims()
        if source.is_scalar():
            shape = List[Int](length=len(counts), fill=1)
        var dims = result_shape(shape, counts)
        var offsets = start_offsets(shape, counts, dims)
        comptime if Self.coordinates:
            return coordinate_definition(source, shape, dims, offsets)
        else:
            return list_definition(source, shape, dims, offsets)

    @staticmethod
    def monad(y: Noun) raises -> Noun:
        raise Error("experiment requires dyadic take")

    @staticmethod
    def describe() -> String:
        return "take reference cell"

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return VECTOR_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK
