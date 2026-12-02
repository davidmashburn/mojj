"""Ordered Float64 prefix scans over owned nouns in C order."""

from std.collections import List

from ._verb_base import Verb
from .nouns import Noun
from .numpy_arrays import _axis, _owned_array, _validate_float64
from .verbs import Plus, Times


def _scan[Op: Verb](y: Noun, axis: Int, flatten: Bool) raises -> Noun:
    _validate_float64(y)
    var dims = y.dims()
    if flatten or y.is_scalar():
        dims = List[Int]([y.length()])
    var selected = _axis(len(dims), axis)
    var data = List[Float64]([y.float_value]) if y.is_scalar() else y.float_values.copy()
    if len(data) == 0:
        return _owned_array(data^, dims)
    var stride = 1
    for i in range(selected + 1, len(dims)):
        stride *= dims[i]
    var block = dims[selected] * stride
    for base in range(0, len(data), block):
        if stride == 1:
            var total = data[base]
            for i in range(base + 1, base + block):
                total = Op.float64_dyad(total, data[i])
                data[i] = total
        else:
            for i in range(base + stride, base + block):
                data[i] = Op.float64_dyad(data[i - stride], data[i])
    return _owned_array(data^, dims)


def numpy_cumsum(y: Noun) raises -> Noun:
    """Accumulate sums in flattened C order, returning a vector."""
    return _scan[Plus](y, 0, True)


def numpy_cumsum(y: Noun, axis: Int) raises -> Noun:
    """Accumulate sums along one signed axis. Scalars become length-one vectors."""
    return _scan[Plus](y, axis, False)


def numpy_cumprod(y: Noun) raises -> Noun:
    """Accumulate products in flattened C order, returning a vector."""
    return _scan[Times](y, 0, True)


def numpy_cumprod(y: Noun, axis: Int) raises -> Noun:
    """Accumulate products along one signed axis. Scalars become length-one vectors."""
    return _scan[Times](y, axis, False)
