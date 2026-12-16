"""Matched leading-axis reverse definitions. Native reverse is an oracle only."""

from std.collections import List

from mojj._atomic import _empty
from mojj._noun_storage import _validate_owned
from mojj._verb_base import Verb, WHOLE_NOUN_RANK
from mojj.arrays import _append_atom
from mojj.nouns import Noun, shape_size


def list_definition(source: Noun, shape: List[Int]) raises -> Noun:
    var output = _empty(source.dtype)
    var atoms = shape_size(shape)
    if len(shape) == 0:
        _append_atom(output, source.at(0))
    elif atoms > 0:
        # Enumerate leading items backwards, each item's ravel forwards.
        # The zero-domain check precedes division and all enumeration.
        var width = atoms // shape[0]
        for item in range(shape[0] - 1, -1, -1):
            for offset in range(width):
                _append_atom(output, source.at(item * width + offset))
    output.set_shape(shape)
    return output^


def coordinate_pick(source: Noun, shape: List[Int], coordinate: List[Int]) raises -> Noun:
    var address = 0
    for axis in range(len(shape)):
        address = address * shape[axis] + coordinate[axis]
    return source.at(address)


def coordinate_definition(source: Noun, shape: List[Int]) raises -> Noun:
    var output = _empty(source.dtype)
    var coordinate = List[Int](length=len(shape), fill=0)
    var original = coordinate.copy()
    # Typed tabulation in row-major order. Empty domains never call pick.
    for _ in range(shape_size(shape)):
        for axis in range(len(shape)):
            original[axis] = coordinate[axis]
        if len(shape) > 0:
            original[0] = shape[0] - 1 - coordinate[0]
        _append_atom(output, coordinate_pick(source, shape, original))
        for axis in range(len(shape) - 1, -1, -1):
            coordinate[axis] += 1
            if coordinate[axis] < shape[axis]:
                break
            coordinate[axis] = 0
    output.set_shape(shape)
    return output^


struct ReferenceCell[coordinates: Bool](Verb):
    @staticmethod
    def monad(source: Noun) raises -> Noun:
        _validate_owned(source)
        var shape = source.dims()
        comptime if Self.coordinates:
            return coordinate_definition(source, shape)
        else:
            return list_definition(source, shape)

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        raise Error("experiment defines monadic reverse only")

    @staticmethod
    def describe() -> String:
        return "leading-axis reverse reference cell"

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK
