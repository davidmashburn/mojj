"""Cross coordinate/span traversal with boxed append/direct typed storage."""

from std.collections import List

from mojj._atomic import _empty
from mojj._verb_base import Verb, WHOLE_NOUN_RANK
from mojj.arrays import _append_atom
from mojj.nouns import Noun, VECTOR_RANK
from models import take_counts, result_shape, start_offsets, output_size, zero
from lowering import spans, copy_span


def typed_output(source: Noun, atoms: Int) -> Noun:
    var result = _empty(source.dtype)
    if source.is_float64():
        result.float_values = List[Float64](length=atoms, fill=0.0)
    elif source.is_int():
        result.int_values = List[Int](length=atoms, fill=0)
    else:
        result.bool_values = List[Bool](length=atoms, fill=False)
    return result^


def atomwise[typed: Bool](source: Noun, shape: List[Int], dims: List[Int], offsets: List[Int]) raises -> Noun:
    var atoms = output_size(dims, source)
    var result = _empty(source.dtype)
    comptime if typed:
        result = typed_output(source, atoms)
    var padding = zero(source)
    var coordinate = List[Int](length=len(dims), fill=0)
    var original = coordinate.copy()
    for flat in range(atoms):
        var inside = True
        for axis in range(len(dims)):
            original[axis] = coordinate[axis] + offsets[axis]
            inside = inside and original[axis] >= 0 and original[axis] < shape[axis]
        if inside:
            var address = 0
            for axis in range(len(shape)):
                address = address * shape[axis] + original[axis]
            comptime if typed:
                copy_span(result, source, flat, address, 1)
            else:
                _append_atom(result, source.at(address))
        else:
            comptime if not typed:
                _append_atom(result, padding)
        for axis in range(len(dims) - 1, -1, -1):
            coordinate[axis] += 1
            if coordinate[axis] < dims[axis]:
                break
            coordinate[axis] = 0
    result.set_shape(dims)
    return result^


def fill(mut result: Noun, atom: Noun, count: Int) raises:
    for _ in range(count):
        _append_atom(result, atom)


def span_boxed(source: Noun, shape: List[Int], dims: List[Int], offsets: List[Int]) raises -> Noun:
    var atoms = output_size(dims, source)
    if len(dims) == 0:
        return source.copy()
    var result = _empty(source.dtype)
    var padding = zero(source)
    if atoms == 0 or source.length() == 0:
        fill(result, padding, atoms)
        result.set_shape(dims)
        return result^
    var last = len(dims) - 1
    var width = dims[last]
    var left = max(0, -offsets[last])
    var end = min(width, shape[last] - offsets[last])
    var copied = max(0, end - left)
    var coordinate = List[Int](length=last, fill=0)
    var original = coordinate.copy()
    for _ in range(atoms // width):
        var inside = copied > 0
        for axis in range(last):
            original[axis] = coordinate[axis] + offsets[axis]
            inside = inside and original[axis] >= 0 and original[axis] < shape[axis]
        if inside:
            var origin = 0
            for axis in range(last):
                origin = origin * shape[axis] + original[axis]
            origin = origin * shape[last] + (left + offsets[last])
            fill(result, padding, left)
            for i in range(copied):
                _append_atom(result, source.at(origin + i))
            fill(result, padding, width - left - copied)
        else:
            fill(result, padding, width)
        for axis in range(last - 1, -1, -1):
            coordinate[axis] += 1
            if coordinate[axis] < dims[axis]:
                break
            coordinate[axis] = 0
    result.set_shape(dims)
    return result^


struct TraversalCell[by_span: Bool, typed: Bool](Verb):
    @staticmethod
    def dyad(control: Noun, source: Noun) raises -> Noun:
        var counts = take_counts(control, source)
        var shape = source.dims()
        if source.is_scalar():
            shape = List[Int](length=len(counts), fill=1)
        var dims = result_shape(shape, counts)
        var offsets = start_offsets(shape, counts, dims)
        comptime if Self.by_span:
            comptime if Self.typed:
                return spans(source, shape, dims, offsets)
            else:
                return span_boxed(source, shape, dims, offsets)
        else:
            return atomwise[Self.typed](source, shape, dims, offsets)

    @staticmethod
    def monad(y: Noun) raises -> Noun:
        raise Error("experiment requires dyadic take")

    @staticmethod
    def describe() -> String:
        return "take traversal experiment"

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return VECTOR_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK
