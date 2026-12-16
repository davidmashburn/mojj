"""Two dyadic transpose definitions for dense Mojj nouns. Native transpose is the test oracle only."""

from std.collections import List
from std.sys import size_of

from mojj._atomic import _empty
from mojj._noun_storage import _validate_owned
from mojj._verb_base import Verb, WHOLE_NOUN_RANK
from mojj.arrays import _append_atom, _integer_control
from mojj.nouns import Noun, VECTOR_RANK, shape_size


def axis_order(axes: Noun, rank: Int) raises -> List[Int]:
    # Conversion of the entire control precedes range and distinctness checks.
    var selected = List[Int]()
    for index in range(axes.length()):
        selected.append(_integer_control(axes.at(index), "transpose"))
    var used = List[Bool](length=rank, fill=False)
    for i in range(len(selected)):
        var axis = selected[i]
        if axis < 0:
            axis += rank
        if axis < 0 or axis >= rank or used[axis]:
            raise Error("transpose axes must be distinct and in range")
        used[axis] = True
        selected[i] = axis
    var order = List[Int]()
    for axis in range(rank):
        if not used[axis]:
            order.append(axis)
    order.extend(selected^)
    return order^


def list_definition(source: Noun, shape: List[Int], order: List[Int], dims: List[Int]) raises -> Noun:
    var output = _empty(source.dtype)
    var atoms = shape_size(dims)
    if atoms > Int.MAX // size_of[Int]():
        raise Error("list of source offsets exceeds Int byte range")
    if atoms > 0:
        var strides = List[Int](length=len(shape), fill=1)
        for i in range(len(shape) - 2, -1, -1):
            strides[i] = shape[i + 1] * strides[i + 1]

        # Expand a list of partial offsets, one output axis at a time.
        var offsets: List[Int] = [0]
        for axis in order:
            var expanded = List[Int](capacity=len(offsets) * shape[axis])
            for base in offsets:
                for digit in range(shape[axis]):
                    expanded.append(base + digit * strides[axis])
            offsets = expanded^
        for offset in offsets:
            _append_atom(output, source.at(offset))
    output.set_shape(dims)
    return output^


def coordinate_pick(source: Noun, shape: List[Int], coordinate: List[Int]) raises -> Noun:
    var address = 0
    for axis in range(len(shape)):
        address = address * shape[axis] + coordinate[axis]
    return source.at(address)


def coordinate_definition(source: Noun, shape: List[Int], order: List[Int], dims: List[Int]) raises -> Noun:
    var output = _empty(source.dtype)
    var coord = List[Int](length=len(dims), fill=0)
    var original = coord.copy()
    # Typed tabulation, with coordinates visited in row-major order.
    for _ in range(shape_size(dims)):
        for axis in range(len(order)):
            original[order[axis]] = coord[axis]
        _append_atom(output, coordinate_pick(source, shape, original))
        for axis in range(len(dims) - 1, -1, -1):
            coord[axis] += 1
            if coord[axis] < dims[axis]:
                break
            coord[axis] = 0
    output.set_shape(dims)
    return output^


struct ReferenceCell[coordinates: Bool](Verb):
    @staticmethod
    def dyad(axes: Noun, source: Noun) raises -> Noun:
        _validate_owned(source)
        _validate_owned(axes)
        var shape = source.dims()
        var order = axis_order(axes, len(shape))
        var dims = List[Int]()
        for axis in order:
            dims.append(shape[axis])
        comptime if Self.coordinates:
            return coordinate_definition(source, shape, order, dims)
        else:
            return list_definition(source, shape, order, dims)

    @staticmethod
    def describe() -> String:
        return "transpose reference cell"

    @staticmethod
    def monad(y: Noun) raises -> Noun:
        raise Error("experiment requires dyadic transpose")

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return VECTOR_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK
