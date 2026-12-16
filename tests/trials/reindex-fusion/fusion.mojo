"""Whole-cell transpose then take, with one final typed tabulation."""

from std.collections import List
from std.math import isinf

from mojj._atomic import _empty
from mojj._noun_storage import _validate_owned
from mojj.arrays import Take, Transpose, _append_atom, _integer_control
from mojj.nouns import Noun, VECTOR_RANK
from take_baseline import output_size, result_shape, start_offsets, zero
from transpose_baseline import axis_order


def sequential(axes: Noun, control: Noun, source: Noun) raises -> Noun:
    var intermediate = Transpose.dyad(axes, source)
    return Take.dyad(control, intermediate)


def counts_for_shape(control: Noun, shape: List[Int]) raises -> List[Int]:
    # Adapt baseline take_counts to shape metadata, without a placeholder noun.
    var scalar = len(shape) == 0
    if not scalar and control.length() > len(shape):
        raise Error("take/drop count has too many axes")
    var counts = List[Int]()
    for axis in range(control.length()):
        var atom = control.at(axis)
        if atom.is_float64() and isinf(atom.as_float()):
            var extent = 1 if scalar else shape[axis]
            counts.append(extent if atom.as_float() > 0 else -extent)
        else:
            counts.append(_integer_control(atom, "take/drop"))
    return counts^


def fused(axes: Noun, control: Noun, source: Noun) raises -> Noun:
    # Source and transpose control admission precede transpose axis conversion.
    _validate_owned(source)
    _validate_owned(axes)
    if axes.rank > VECTOR_RANK or control.rank > VECTOR_RANK:
        raise Error("fusion experiment requires atom or list controls")
    var shape = source.dims()
    var order = axis_order(axes, len(shape))
    var intermediate_shape = List[Int]()
    for axis in order:
        intermediate_shape.append(shape[axis])
    # Preserve intermediate validation even if final tabulation has no atoms.
    # On admitted owned inputs these counts equal the source's existing counts.
    _ = output_size(intermediate_shape, source)

    _validate_owned(control)
    var counts = counts_for_shape(control, intermediate_shape)
    var take_shape = intermediate_shape.copy()
    if source.is_scalar():
        take_shape = List[Int](length=len(counts), fill=1)
    var dims = result_shape(take_shape, counts)
    var offsets = start_offsets(take_shape, counts, dims)
    var atoms = output_size(dims, source)
    var result = _empty(source.dtype)
    var coordinate = List[Int](length=len(dims), fill=0)
    var in_intermediate = coordinate.copy()
    var original = List[Int](length=len(shape), fill=0)
    for _ in range(atoms):
        var inside = True
        for axis in range(len(dims)):
            var digit = coordinate[axis] + offsets[axis]
            in_intermediate[axis] = digit
            inside = inside and digit >= 0 and digit < take_shape[axis]
        if inside:
            # Take inverse map, then transpose inverse map. No atom is read
            # until every intermediate coordinate is known to be in bounds.
            for axis in range(len(order)):
                original[order[axis]] = in_intermediate[axis]
            var address = 0
            for axis in range(len(shape)):
                address = address * shape[axis] + original[axis]
            _append_atom(result, source.at(address))
        else:
            _append_atom(result, zero(source))
        for axis in range(len(dims) - 1, -1, -1):
            coordinate[axis] += 1
            if coordinate[axis] < dims[axis]:
                break
            coordinate[axis] = 0
    result.set_shape(dims)
    return result^
