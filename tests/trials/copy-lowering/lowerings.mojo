"""Execution experiments; share admission/shape with the stable reference pair."""

from std.collections import List

from mojj._atomic import _empty
from mojj._verb_base import Verb, WHOLE_NOUN_RANK
from mojj.arrays import Copy, _append_atom, _output_size
from mojj.nouns import Noun, VECTOR_RANK, shape_size
from models import controls, result_shape, list_definition, coordinate_definition


struct Mode:
    comptime EXPANSION = 0
    comptime UPPER_BOUND = 1
    comptime CURSOR = 2
    comptime FORWARD = 3
    comptime NATIVE = 4


def stream_definition[cursor: Bool](counts: List[Int], scalar: Bool, source: Noun, dims: List[Int]) raises -> Noun:
    var size = _output_size(dims, source.dtype)
    var output = _empty(source.dtype)
    # Guard before visiting counts/items or multiplying trailing extents.
    if size > 0:
        var tail = List[Int]()
        for axis in range(1, len(dims)):
            tail.append(dims[axis])
        var width = shape_size(tail)
        comptime if cursor:
            var item = 0
            var remaining = counts[0]
            for _ in range(dims[0]):
                while remaining == 0:
                    item += 1
                    remaining = counts[0] if scalar else counts[item]
                var start = 0 if source.is_scalar() else item * width
                for offset in range(width):
                    _append_atom(output, source.at(start + offset))
                remaining -= 1
        else:
            var items = len(counts) if source.is_scalar() and not scalar else 1 if source.is_scalar() else source.axis_length(0)
            for item in range(items):
                var repetitions = counts[0] if scalar else counts[item]
                var start = 0 if source.is_scalar() else item * width
                for _ in range(repetitions):
                    for offset in range(width):
                        _append_atom(output, source.at(start + offset))
    output.set_shape(dims)
    return output^


struct Candidate[mode: Int](Verb):
    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        comptime if Self.mode == Mode.NATIVE:
            return Copy.dyad(x, y)
        else:
            var counts = controls(x)
            var dims = result_shape(counts, x.is_scalar(), y)
            comptime if Self.mode == Mode.EXPANSION:
                return list_definition(counts, x.is_scalar(), y, dims)
            elif Self.mode == Mode.UPPER_BOUND:
                return coordinate_definition(counts, x.is_scalar(), y, dims)
            elif Self.mode == Mode.CURSOR:
                return stream_definition[True](counts, x.is_scalar(), y, dims)
            else:
                return stream_definition[False](counts, x.is_scalar(), y, dims)

    @staticmethod
    def monad(y: Noun) raises -> Noun:
        raise Error("lowering experiment requires dyadic copy")

    @staticmethod
    def describe() -> String:
        return "copy execution candidate"

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return VECTOR_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK
