"""Trailing-axis broadcasting and first differences for owned Float64 nouns."""

from std.collections import List

from ._numpy_layout import _axis, _output_size, _owned_array, _validate_float64
from ._verb_base import Verb
from .verbs import Divide, Minus, Plus, Times
from .scientific import diff
from .nouns import Noun, VECTOR_RANK
from .numpy_reductions import _Float64Source, _source_axis_sum, numpy_sum


def numpy_add(x: Noun, y: Noun) raises -> Noun:
    """Add Float64 nouns using NumPy trailing-axis broadcasting."""
    return _broadcast[Plus](x, y)


def numpy_subtract(x: Noun, y: Noun) raises -> Noun:
    """Subtract Float64 nouns using NumPy trailing-axis broadcasting."""
    return _broadcast[Minus](x, y)


def numpy_multiply(x: Noun, y: Noun) raises -> Noun:
    """Multiply Float64 nouns using NumPy trailing-axis broadcasting."""
    return _broadcast[Times](x, y)


def numpy_divide(x: Noun, y: Noun) raises -> Noun:
    """Divide Float64 nouns using NumPy trailing-axis broadcasting."""
    return _broadcast[Divide](x, y)


def _broadcast[Op: Verb](x: Noun, y: Noun) raises -> Noun:
    _validate_float64(x)
    _validate_float64(y)
    if x.is_scalar() and y.is_scalar():
        return Noun(Op.float64_dyad(x.float_value, y.float_value))
    var left_dims = x.dims()
    var right_dims = y.dims()
    var rank = max(x.rank, y.rank)
    var dims = List[Int]()
    for axis in range(rank):
        var left = 1
        var right = 1
        if axis >= rank - x.rank:
            left = left_dims[axis - (rank - x.rank)]
        if axis >= rank - y.rank:
            right = right_dims[axis - (rank - y.rank)]
        if left == right or right == 1:
            dims.append(left)
        elif left == 1:
            dims.append(right)
        else:
            raise Error("numpy broadcast shape mismatch")
    var count = _output_size(dims)
    var data = List[Float64](length=count, fill=0.0)
    # Empty shapes may have enormous axes: no strides are needed for them.
    if count == 0:
        return _owned_array(data^, dims)
    if x.is_scalar():
        for flat in range(count):
            data[flat] = Op.float64_dyad(x.float_value, y.float_values[flat])
        return _owned_array(data^, dims)
    if y.is_scalar():
        for flat in range(count):
            data[flat] = Op.float64_dyad(x.float_values[flat], y.float_value)
        return _owned_array(data^, dims)
    if x.same_shape(y):
        for flat in range(count):
            data[flat] = Op.float64_dyad(x.float_values[flat], y.float_values[flat])
        return _owned_array(data^, dims)
    if x.is_vector() and y.rank > VECTOR_RANK:
        if left_dims[0] == right_dims[y.rank - 1]:
            for flat in range(count):
                data[flat] = Op.float64_dyad(x.float_values[flat % left_dims[0]], y.float_values[flat])
            return _owned_array(data^, dims)
    if y.is_vector() and x.rank > VECTOR_RANK:
        if right_dims[0] == left_dims[x.rank - 1]:
            for flat in range(count):
                data[flat] = Op.float64_dyad(x.float_values[flat], y.float_values[flat % right_dims[0]])
            return _owned_array(data^, dims)
    for flat in range(count):
        var remaining = flat
        var left_index = 0
        var right_index = 0
        var left_stride = 1
        var right_stride = 1
        for axis in range(rank - 1, -1, -1):
            var coordinate = remaining % dims[axis]
            remaining //= dims[axis]
            var left_axis = axis - (rank - x.rank)
            if left_axis >= 0:
                var extent = left_dims[left_axis]
                if extent != 1:
                    left_index += coordinate * left_stride
                left_stride *= extent
            var right_axis = axis - (rank - y.rank)
            if right_axis >= 0:
                var extent = right_dims[right_axis]
                if extent != 1:
                    right_index += coordinate * right_stride
                right_stride *= extent
        data[flat] = Op.float64_dyad(x.float_values[left_index], y.float_values[right_index])
    return _owned_array(data^, dims)


def numpy_diff(y: Noun, axis: Int = -1) raises -> Noun:
    """Return the first forward difference along one signed axis."""
    _validate_float64(y)
    if y.is_scalar():
        raise Error("numpy_diff requires an array with at least one axis")
    var normalized = _axis(y.rank, axis)
    if y.is_vector():
        return Noun.from_owned_float64(diff(y.float_values))
    var dims = y.dims()
    var extent = dims[normalized]
    dims[normalized] = max(extent - 1, 0)
    var count = _output_size(dims)
    var data = List[Float64](length=count, fill=0.0)
    if count == 0:
        return _owned_array(data^, dims)
    var inner = 1
    for trailing in range(normalized + 1, y.rank):
        inner *= dims[trailing]
    var output_block = dims[normalized] * inner
    for flat in range(count):
        var source = flat + (flat // output_block) * inner
        data[flat] = y.float_values[source + inner] - y.float_values[source]
    return _owned_array(data^, dims)
