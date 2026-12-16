"""Matched counted-copy definitions; native Copy is never called here."""

from std.collections import List
from std.sys import size_of

from mojj._atomic import _empty
from mojj._verb_base import Verb, WHOLE_NOUN_RANK, _checked_add
from mojj.arrays import _append_atom, _integer_control, _output_size
from mojj.nouns import Noun, VECTOR_RANK, shape_size


def controls(counts: Noun) raises -> List[Int]:
    if counts.rank > VECTOR_RANK:
        raise Error("copy requires an integer atom or list")
    var result = List[Int]()
    # Convert the whole control before length, sign, and sum checks.
    for i in range(counts.length()):
        result.append(_integer_control(counts.at(i), "copy"))
    return result^


def result_shape(counts: List[Int], scalar: Bool, source: Noun) raises -> List[Int]:
    var dims = source.dims()
    if source.is_scalar():
        dims.append(1)
    var items = len(counts) if source.is_scalar() and not scalar else dims[0]
    if not scalar and len(counts) != items:
        raise Error("copy count and item lengths disagree")
    var total = 0
    for count in counts:
        if count < 0:
            raise Error("copy counts must be nonnegative")
        if not scalar:
            total = _checked_add(total, count, "copy")
    if scalar:
        var product = Int128(counts[0]) * Int128(items)
        if product > Int128(Int.MAX):
            raise Error("copy result exceeds Int64 range")
        total = Int(product)
    dims[0] = total
    return dims^


def list_map_guard(items: Int) raises:
    if items > Int.MAX // size_of[Int]():
        raise Error("list of source items exceeds Int byte range")


def list_definition(counts: List[Int], scalar: Bool, source: Noun, dims: List[Int]) raises -> Noun:
    var size = _output_size(dims, source.dtype)
    var output = _empty(source.dtype)
    # A zero-atom domain needs no map, even with enormous leading extents.
    if size > 0:
        list_map_guard(dims[0])
        var items = len(counts) if source.is_scalar() and not scalar else 1 if source.is_scalar() else source.axis_length(0)
        var item_map = List[Int](capacity=dims[0])
        for item in range(items):
            var count = counts[0] if scalar else counts[item]
            for _ in range(count):
                item_map.append(0 if source.is_scalar() else item)
        var tail = List[Int]()
        for axis in range(1, len(dims)):
            tail.append(dims[axis])
        var item_size = shape_size(tail)
        # Ravel/pick and same-count reshape. No output positions are supplied.
        for item in item_map:
            for offset in range(item_size):
                _append_atom(output, source.at(item * item_size + offset))
    output.set_shape(dims)
    return output^


def coordinate_pick(source: Noun, coordinate: List[Int]) raises -> Noun:
    var address = 0
    for axis in range(source.rank):
        address = address * source.axis_length(axis) + coordinate[axis]
    return source.at(address)


def coordinate_definition(counts: List[Int], scalar: Bool, source: Noun, dims: List[Int]) raises -> Noun:
    var size = _output_size(dims, source.dtype)
    var output = _empty(source.dtype)
    if size > 0:
        var ends = List[Int]()
        if not scalar:
            var total = 0
            for count in counts:
                total += count
                ends.append(total)
        var coordinate = List[Int](length=len(dims), fill=0)
        var original = List[Int](length=source.rank, fill=0)
        # Typed tabulation calls this atom rule in row-major coordinate order.
        for _ in range(size):
            if not source.is_scalar():
                var item: Int
                if scalar:
                    item = coordinate[0] // counts[0]
                else:
                    # First prefix endpoint strictly greater than output row.
                    var lower = 0
                    var upper = len(ends)
                    while lower < upper:
                        var middle = lower + (upper - lower) // 2
                        if ends[middle] <= coordinate[0]:
                            lower = middle + 1
                        else:
                            upper = middle
                    item = lower
                for axis in range(source.rank):
                    original[axis] = coordinate[axis]
                original[0] = item
            _append_atom(output, coordinate_pick(source, original))
            for axis in range(len(dims) - 1, -1, -1):
                coordinate[axis] += 1
                if coordinate[axis] < dims[axis]:
                    break
                coordinate[axis] = 0
    output.set_shape(dims)
    return output^


struct ReferenceCell[coordinates: Bool](Verb):
    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        var counts = controls(x)
        var dims = result_shape(counts, x.is_scalar(), y)
        comptime if Self.coordinates:
            return coordinate_definition(counts, x.is_scalar(), y, dims)
        else:
            return list_definition(counts, x.is_scalar(), y, dims)

    @staticmethod
    def monad(y: Noun) raises -> Noun:
        raise Error("experiment requires dyadic copy")

    @staticmethod
    def describe() -> String:
        comptime if Self.coordinates:
            return "coordinate copy reference cell"
        else:
            return "list copy reference cell"

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return VECTOR_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK
