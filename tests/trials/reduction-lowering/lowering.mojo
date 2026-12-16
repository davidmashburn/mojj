"""Coordinate-gathered cells retain native insert's whole-cell call sequence."""

from std.collections import List

from mojj._atomic import _empty, _append
from mojj._verb_base import Verb
from mojj.nouns import Noun, shape_size


def coordinate_cell(source: Noun, shape: List[Int], dims: List[Int], axis: Int, row: Int) raises -> Noun:
    var cell = _empty(source.dtype)
    var q = List[Int](length=len(dims), fill=0)
    for _ in range(shape_size(dims)):
        var address = 0
        for i in range(len(shape)):
            var digit = row if i == axis else q[i if i < axis else i - 1]
            address = address * shape[i] + digit
        _append(cell, source.at(address))
        for i in range(len(dims) - 1, -1, -1):
            q[i] += 1
            if q[i] < dims[i]:
                break
            q[i] = 0
    cell.set_shape(dims)
    return cell^


def definition[Op: Verb](source: Noun, axis: Int = 0) raises -> Noun:
    if source.rank == 0:
        return source.copy()
    var shape = source.dims()
    if axis < 0 or axis >= len(shape):
        raise Error("lowering axis must be nonnegative and in range")
    var dims = shape.copy()
    var rows = dims.pop(axis)
    var width = shape_size(dims)
    if rows == 0:
        # Lookup is observable even if width is zero.
        var identity = Op.insert_identity(source.dtype)
        var result = _empty(identity.dtype)
        for _ in range(width):
            _append(result, identity)
        result.set_shape(dims)
        return result^
    if source.rank == 1 and source.is_float64() and Op.has_float64_dyad():
        # Preserve native vector insert's advertised Float64 scalar kernel.
        var accumulator = source.at(rows - 1).as_float()
        for step in range(1, rows):
            accumulator = Op.float64_dyad(source.at(rows - 1 - step).as_float(), accumulator)
        return Noun(accumulator)

    var folded = coordinate_cell(source, shape, dims, axis, rows - 1)
    for step in range(1, rows):
        var left = coordinate_cell(source, shape, dims, axis, rows - 1 - step)
        # A whole cell is evaluated before starting the next fold step. Its
        # homogeneous dtype is retained, including promotion by another column.
        folded = Op.dyad(left, folded)
    return folded^
