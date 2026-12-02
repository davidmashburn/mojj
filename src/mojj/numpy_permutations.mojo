"""Owned NumPy axis permutations for Bool, Int64 and Float64 arrays."""

from std.collections import List
from std.sys import size_of

from ._noun_storage import _validate_owned
from ._numpy_layout import _axis, _numpy_shape_size
from .arrays import _transpose
from .nouns import Noun, VECTOR_RANK


def _validate(y: Noun) raises:
    _validate_owned(y)
    if y.rank > VECTOR_RANK:
        var width = size_of[Bool]() if y.is_bool() else size_of[Float64]()
        _ = _numpy_shape_size["numpy axis permutation"](y._dimensions, width)


def _axes(rank: Int, axes: List[Int]) raises -> List[Int]:
    var seen = List[Bool](length=rank, fill=False)
    var result = List[Int](capacity=len(axes))
    for value in axes:
        var axis = _axis(rank, value)
        if seen[axis]:
            raise Error("numpy permutation axes must be distinct")
        seen[axis] = True
        result.append(axis)
    return result^


def numpy_transpose(y: Noun) raises -> Noun:
    """Reverse all axes and return independent storage."""
    _validate(y)
    var axes = List[Int](capacity=y.rank)
    for axis in range(y.rank - 1, -1, -1):
        axes.append(axis)
    return _transpose(y, axes)


def numpy_transpose(y: Noun, axes: List[Int]) raises -> Noun:
    """Permute axes in the specified order and return independent storage."""
    _validate(y)
    if len(axes) != y.rank:
        raise Error("numpy_transpose requires one axis per input dimension")
    return _transpose(y, _axes(y.rank, axes))


def numpy_swapaxes(y: Noun, axis1: Int, axis2: Int) raises -> Noun:
    """Exchange two signed axes and return independent storage."""
    _validate(y)
    var a = _axis(y.rank, axis1)
    var b = _axis(y.rank, axis2)
    var axes = List[Int](capacity=y.rank)
    for i in range(y.rank):
        axes.append(i)
    axes[a] = b
    axes[b] = a
    return _transpose(y, axes)


def numpy_moveaxis(y: Noun, source: List[Int], destination: List[Int]) raises -> Noun:
    """Move each source axis to its destination, preserving the other axes' order."""
    _validate(y)
    if len(source) != len(destination):
        raise Error("numpy_moveaxis source and destination lengths must match")
    var src = _axes(y.rank, source)
    var dst = _axes(y.rank, destination)
    var moved = List[Bool](length=y.rank, fill=False)
    var axes = List[Int](length=y.rank, fill=-1)
    for i in range(len(src)):
        axes[dst[i]] = src[i]
        moved[src[i]] = True
    var next_source = 0
    for i in range(y.rank):
        if axes[i] < 0:
            while moved[next_source]:
                next_source += 1
            axes[i] = next_source
            next_source += 1
    return _transpose(y, axes)


# Constrain this overload after inference so Mojo can resolve plain list literals.
def numpy_moveaxis[T: Intable](y: Noun, source: T, destination: T) raises -> Noun where T == Int:
    """Move one axis and return independent storage."""
    return numpy_moveaxis(y, [Int(source)], [Int(destination)])


def numpy_moveaxis[T: Intable](y: Noun, source: T, destination: List[Int]) raises -> Noun where T == Int:
    return numpy_moveaxis(y, [Int(source)], destination)


def numpy_moveaxis[T: Intable](y: Noun, source: List[Int], destination: T) raises -> Noun where T == Int:
    return numpy_moveaxis(y, source, [Int(destination)])


def numpy_transpose[T: Intable](y: Noun, axis: T) raises -> Noun where T == Int:
    return numpy_transpose(y, [Int(axis)])
