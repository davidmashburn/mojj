"""Matched ordered axis reductions; native Insert/Transpose are oracle-only."""

from std.collections import List
from std.sys import size_of

from mojj._atomic import _empty, _append
from mojj._verb_base import Verb
from mojj.nouns import Noun, shape_size


def result_shape(source: Noun, axis: Int) raises -> List[Int]:
    var dims = source.dims()
    if axis < 0 or axis >= len(dims):
        raise Error("reference axis must be nonnegative and in range")
    _ = dims.pop(axis)
    return dims^


def empty_result[Op: Verb](source: Noun, rows: Int, dims: List[Int]) raises -> Noun:
    # This is a shared cell-type rule, not an atom sampled from empty input.
    # The identity must be requested even when the output frame is empty.
    var output = _empty(source.dtype)
    if rows == 0:
        var identity = Op.insert_identity(source.dtype)
        output = _empty(identity.dtype)
        for _ in range(shape_size(dims)):
            _append(output, identity)
    elif rows > 1:
        # For the scoped atomic verbs, one empty dyad determines the stable
        # fold dtype (in particular Bool + Bool produces Int, even at width 0).
        output = Op.dyad(output, output)
    output.set_shape(dims)
    return output^


def list_definition[Op: Verb](source: Noun, axis: Int = 0) raises -> Noun:
    if source.rank == 0:
        return source.copy()
    var shape = source.dims()
    var dims = result_shape(source, axis)
    var rows = shape[axis]
    var width = shape_size(dims)
    if rows == 0 or width == 0:
        return empty_result[Op](source, rows, dims)
    if width > Int.MAX // size_of[Int]():
        raise Error("reference frame offsets exceed Int byte range")

    var strides = List[Int](length=len(shape), fill=1)
    for i in range(len(shape) - 2, -1, -1):
        strides[i] = strides[i + 1] * shape[i + 1]
    var bases: List[Int] = [0]
    for i in range(len(shape)):
        if i != axis:
            var expanded = List[Int](capacity=len(bases) * shape[i])
            for base in bases:
                for digit in range(shape[i]):
                    expanded.append(base + digit * strides[i])
            bases = expanded^

    var output = _empty(source.dtype)
    for base in bases:
        # Typed list construction and a specified right fold are capabilities.
        var lane = _empty(source.dtype)
        for row in range(rows):
            _append(lane, source.at(base + row * strides[axis]))
        var folded = lane.at(rows - 1)
        for step in range(1, rows):
            folded = Op.dyad(lane.at(rows - 1 - step), folded)
        _append(output, folded)
    output.set_shape(dims)
    return output^


def coordinate_pick(source: Noun, shape: List[Int], coordinate: List[Int]) raises -> Noun:
    var address = 0
    for i in range(len(shape)):
        address = address * shape[i] + coordinate[i]
    return source.at(address)


def coordinate_definition[Op: Verb](source: Noun, axis: Int = 0) raises -> Noun:
    if source.rank == 0:
        return source.copy()
    var shape = source.dims()
    var dims = result_shape(source, axis)
    var rows = shape[axis]
    var width = shape_size(dims)
    if rows == 0 or width == 0:
        return empty_result[Op](source, rows, dims)

    var output = _empty(source.dtype)
    var q = List[Int](length=len(dims), fill=0)
    var p = List[Int](length=len(shape), fill=0)
    # Typed tabulation: insert the reduced-axis digit into each frame coordinate.
    for _ in range(width):
        for i in range(len(shape)):
            if i != axis:
                p[i] = q[i if i < axis else i - 1]
        p[axis] = rows - 1
        var folded = coordinate_pick(source, shape, p)
        for step in range(1, rows):
            p[axis] = rows - 1 - step
            folded = Op.dyad(coordinate_pick(source, shape, p), folded)
        _append(output, folded)
        for i in range(len(dims) - 1, -1, -1):
            q[i] += 1
            if q[i] < dims[i]:
                break
            q[i] = 0
    output.set_shape(dims)
    return output^
