"""Experimental rectangular-take execution by contiguous final-axis spans."""

from std.collections import List

from mojj._atomic import _empty
from mojj._verb_base import Verb, WHOLE_NOUN_RANK
from mojj.nouns import Noun, VECTOR_RANK
from models import take_counts, result_shape, start_offsets, output_size


def copy_span(mut result: Noun, source: Noun, destination: Int, origin: Int, count: Int):
    # Dispatch once per span; copy original typed values without scalar nouns.
    if source.is_float64():
        for i in range(count):
            result.float_values[destination + i] = source.float_value if source.is_scalar() else source.float_values[origin + i]
    elif source.is_int():
        for i in range(count):
            result.int_values[destination + i] = source.int_value if source.is_scalar() else source.int_values[origin + i]
    else:
        for i in range(count):
            result.bool_values[destination + i] = source.bool_value if source.is_scalar() else source.bool_values[origin + i]


def spans(source: Noun, shape: List[Int], dims: List[Int], offsets: List[Int]) raises -> Noun:
    var atoms = output_size(dims, source)
    if len(dims) == 0:
        return source.copy()
    var result = _empty(source.dtype)
    # Typed initialization handles outer padding and both sides of every span.
    if source.is_float64():
        result.float_values = List[Float64](length=atoms, fill=0.0)
    elif source.is_int():
        result.int_values = List[Int](length=atoms, fill=0)
    else:
        result.bool_values = List[Bool](length=atoms, fill=False)
    if atoms == 0 or source.length() == 0:
        result.set_shape(dims)
        return result^

    var last = len(dims) - 1
    var width = dims[last]
    var left = max(0, -offsets[last])
    var end = min(width, shape[last] - offsets[last])
    var copied = max(0, end - left)
    var coordinate = List[Int](length=last, fill=0)
    var original = coordinate.copy()
    for row in range(atoms // width):
        var inside = copied > 0
        # Validate all outer coordinates before forming a linear address.
        for axis in range(last):
            original[axis] = coordinate[axis] + offsets[axis]
            inside = inside and original[axis] >= 0 and original[axis] < shape[axis]
        if inside:
            var origin = 0
            for axis in range(last):
                origin = origin * shape[axis] + original[axis]
            origin = origin * shape[last] + (left + offsets[last])
            copy_span(result, source, row * width + left, origin, copied)
        for axis in range(last - 1, -1, -1):
            coordinate[axis] += 1
            if coordinate[axis] < dims[axis]:
                break
            coordinate[axis] = 0
    result.set_shape(dims)
    return result^


struct SpanCell(Verb):
    @staticmethod
    def dyad(control: Noun, source: Noun) raises -> Noun:
        var counts = take_counts(control, source)
        var shape = source.dims()
        if source.is_scalar():
            shape = List[Int](length=len(counts), fill=1)
        var dims = result_shape(shape, counts)
        return spans(source, shape, dims, start_offsets(shape, counts, dims))

    @staticmethod
    def monad(y: Noun) raises -> Noun:
        raise Error("experiment requires dyadic take")

    @staticmethod
    def describe() -> String:
        return "take span experiment"

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return VECTOR_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK
