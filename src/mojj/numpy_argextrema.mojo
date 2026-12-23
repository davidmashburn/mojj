"""First extremum indices of owned Bool, Int64 and Float64 nouns in C order."""

from std.collections import List

from ._numpy_layout import _axis, _output_size, _validate_bool, _validate_float64, _validate_int64
from .nouns import Noun, VECTOR_RANK


def _arg_lane[minimum: Bool, T: Comparable & ImplicitlyCopyable & Deinitable](
    values: List[T], start: Int, extent: Int, stride: Int,
) -> Int:
    var best = values[start]
    if best != best:
        return 0
    var winner = 0
    for i in range(1, extent):
        var value = values[start + i * stride]
        # Self-inequality identifies either NaN kind and is false for Int and Bool.
        if value != value:
            return i
        if (value < best) if minimum else (value > best):
            best = value
            winner = i
    return winner


def _indices[minimum: Bool, T: Comparable & ImplicitlyCopyable & Deinitable](
    y: Noun, values: List[T], axis: Optional[Int], keepdims: Bool,
) raises -> Noun:
    if y.is_scalar():
        if axis:
            _ = _axis(1, axis.value())
        return Noun(0)

    var dims = y.dims()
    var selected = _axis(y.rank, axis.value()) if axis else 0
    var extent = dims[selected] if axis else len(values)
    if extent == 0:
        comptime name = "argmin" if minimum else "argmax"
        raise Error("attempt to get " + String(name) + " of an empty sequence")

    var output_dims = List[Int](capacity=y.rank)
    for i in range(y.rank):
        if axis and i != selected:
            output_dims.append(dims[i])
        elif keepdims:
            output_dims.append(1)
    if len(output_dims) == 0:
        return Noun(_arg_lane[minimum](values, 0, extent, 1))

    var lanes = _output_size(output_dims)
    var result = Noun(0)
    result.rank = VECTOR_RANK
    result.int_values.reserve(lanes)
    if lanes:
        # Empty outputs never need a stride, including huge zero-volume shapes.
        var stride = 1
        if axis:
            for i in range(selected + 1, y.rank):
                stride *= dims[i]
        for flat in range(lanes):
            var start = (flat // stride) * extent * stride + flat % stride
            result.int_values.append(_arg_lane[minimum](values, start, extent, stride))
    result.set_shape(output_dims)
    return result^


def _argextremum[minimum: Bool](y: Noun, axis: Optional[Int], keepdims: Bool) raises -> Noun:
    if y.is_bool():
        _validate_bool(y)
        return _indices[minimum](y, y.bool_values, axis, keepdims)
    if y.is_int():
        _validate_int64(y)
        return _indices[minimum](y, y.int_values, axis, keepdims)
    if y.is_float64():
        _validate_float64(y)
        return _indices[minimum](y, y.float_values, axis, keepdims)
    raise Error("numpy_argmin and numpy_argmax require a Bool, Int64 or Float64 noun")


def numpy_argmin(y: Noun, axis: Optional[Int] = None, *, keepdims: Bool = False) raises -> Noun:
    """Return the first minimum or NaN's Int64 index, flattening when axis is omitted."""
    return _argextremum[True](y, axis, keepdims)


def numpy_argmax(y: Noun, axis: Optional[Int] = None, *, keepdims: Bool = False) raises -> Noun:
    """Return the first maximum or NaN's Int64 index, flattening when axis is omitted."""
    return _argextremum[False](y, axis, keepdims)
