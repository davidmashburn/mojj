"""Ordered numeric prefix scans over owned nouns in C order."""

from std.collections import List

from ._verb_base import Verb
from .nouns import Noun
from ._numpy_layout import _axis, _owned_array, _validate_bool, _validate_float64, _validate_int64
from .numpy_arrays import _add_int64, _multiply_int64
from .verbs import Plus, Times


def _scan_values[T: ImplicitlyCopyable & Deinitable, op: def(T, T) raises thin -> T](
    var data: List[T], dims: List[Int], selected: Int,
) raises -> List[T]:
    if not len(data):
        return data^
    var stride = 1
    for i in range(selected + 1, len(dims)):
        stride *= dims[i]
    var block = dims[selected] * stride
    for base in range(0, len(data), block):
        if stride == 1:
            var total = data[base]
            for i in range(base + 1, base + block):
                total = op(total, data[i])
                data[i] = total
        else:
            for i in range(base + stride, base + block):
                data[i] = op(data[i - stride], data[i])
    return data^


def _scan[Op: Verb, int_op: def(Int, Int) raises thin -> Int](y: Noun, axis: Int, flatten: Bool) raises -> Noun:
    if y.is_int():
        _validate_int64(y)
    elif y.is_bool():
        _validate_bool(y)
    else:
        _validate_float64(y)
    var dims = y.dims()
    if flatten or y.is_scalar():
        dims = [y.length()]
    var selected = _axis(len(dims), axis)
    if y.is_bool():
        # Widen directly into the output, then scan it in place.
        var counts = List[Int](capacity=y.length())
        if y.is_scalar():
            counts.append(Int(y.bool_value))
        else:
            for atom in y.bool_values:
                counts.append(Int(atom))
        return _owned_array(_scan_values[Int, int_op](counts^, dims, selected), dims)
    if y.is_int():
        var data = List[Int]([y.int_value]) if y.is_scalar() else y.int_values.copy()
        return _owned_array(_scan_values[Int, int_op](data^, dims, selected), dims)
    var data = List[Float64]([y.float_value]) if y.is_scalar() else y.float_values.copy()
    return _owned_array(_scan_values[Float64, Op.float64_dyad](data^, dims, selected), dims)


def numpy_cumsum(y: Noun) raises -> Noun:
    """Accumulate sums in flattened C order, returning a vector."""
    return _scan[Plus, _add_int64](y, 0, True)


def numpy_cumsum(y: Noun, axis: Int) raises -> Noun:
    """Accumulate sums along one signed axis. Scalars become length-one vectors."""
    return _scan[Plus, _add_int64](y, axis, False)


def numpy_cumprod(y: Noun) raises -> Noun:
    """Accumulate products in flattened C order, returning a vector."""
    return _scan[Times, _multiply_int64](y, 0, True)


def numpy_cumprod(y: Noun, axis: Int) raises -> Noun:
    """Accumulate products along one signed axis. Scalars become length-one vectors."""
    return _scan[Times, _multiply_int64](y, axis, False)
