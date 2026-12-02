"""Gather owned Bool, Int64 or Float64 atoms or axis slices with owned Int64 indices."""

from std.collections import List
from std.sys import size_of

from ._atomic import _empty
from ._noun_storage import _validate_int64, _validate_owned
from ._numpy_layout import _axis, _numpy_shape_size
from .nouns import Noun


struct NumpyTakeMode(Equatable, ImplicitlyCopyable):
    """Bounds handling for a NumPy take."""

    var _tag: Int

    def __init__(out self, tag: Int):
        self._tag = tag

    def __eq__(self, other: Self) -> Bool:
        return self._tag == other._tag

    def __ne__(self, other: Self) -> Bool:
        return not self == other

    comptime RAISE = Self(0)
    comptime WRAP = Self(1)
    comptime CLIP = Self(2)


def _normalize(index: Int, extent: Int, mode: NumpyTakeMode) -> Int:
    if mode == NumpyTakeMode.WRAP:
        return index % extent
    if mode == NumpyTakeMode.CLIP:
        return min(max(index, 0), extent - 1)
    return extent + index if index < 0 else index


def _index_at(indices: Noun, j: Int) -> Int:
    return indices.int_value if indices.is_scalar() else indices.int_values[j]


def _gather[T: ImplicitlyCopyable & Deinitable](
    scalar: T, values: List[T], indices: Noun, mode: NumpyTakeMode,
    outer: Int, extent: Int, inner: Int, count: Int,
) -> List[T]:
    if count == 0:
        return List[T]()
    if len(values) == 0:
        # Only a scalar source can have a nonempty result and no vector storage.
        return List[T](length=count, fill=scalar)
    var out = List[T](capacity=count)
    for i in range(outer):
        for j in range(indices.length()):
            var index = _normalize(_index_at(indices, j), extent, mode)
            var start = (i * extent + index) * inner
            for k in range(inner):
                out.append(values[start + k])
    return out^


def numpy_take(
    a: Noun, indices: Noun, axis: Optional[Int] = None, *, mode: NumpyTakeMode = NumpyTakeMode.RAISE,
) raises -> Noun:
    """Gather from row-major flattened data or replace one signed axis with the index shape.

    The result preserves the input dtype. Indices must be Int64. RAISE accepts in-bounds
    negative indices, WRAP reduces modulo the axis length, and CLIP maps all
    negative indices to zero. Scalar data behaves as a vector of length one.
    """
    _validate_owned(a)
    _validate_int64(indices)
    if mode != NumpyTakeMode.RAISE and mode != NumpyTakeMode.WRAP and mode != NumpyTakeMode.CLIP:
        raise Error("unknown NumPy take mode")

    var source_dims = a.dims()
    var index_dims = indices.dims()
    var width = size_of[Bool]() if a.is_bool() else size_of[Float64]()
    _ = _numpy_shape_size["numpy_take"](source_dims, width)
    _ = _numpy_shape_size["numpy_take"](index_dims, size_of[Int]())
    if not axis or a.is_scalar():
        source_dims = [a.length()]
    var selected = _axis(len(source_dims), axis.value()) if axis else 0
    var extent = source_dims[selected]

    var dims = List[Int]()
    var outer = 1
    var inner = 1
    for i in range(selected):
        dims.append(source_dims[i])
        outer *= source_dims[i]
    dims.extend(index_dims^)
    for i in range(selected + 1, len(source_dims)):
        dims.append(source_dims[i])
        inner *= source_dims[i]

    var count = _numpy_shape_size["numpy_take"](dims, width)
    if count and extent == 0:
        raise Error("cannot do a non-empty take from an empty axis")
    # NumPy visits indices for a zero-width trailing block, but skips them
    # when a leading extent is zero. Validate once before reserving the result.
    if outer and mode == NumpyTakeMode.RAISE:
        for j in range(indices.length()):
            var index = _index_at(indices, j)
            if index < -extent or index >= extent:
                raise Error("numpy_take index " + String(index) + " out of bounds for size " + String(extent))
    var result = _empty(a.dtype)
    if a.is_float64():
        result.float_values = _gather(a.float_value, a.float_values, indices, mode, outer, extent, inner, count)
    elif a.is_int():
        result.int_values = _gather(a.int_value, a.int_values, indices, mode, outer, extent, inner, count)
    else:
        result.bool_values = _gather(a.bool_value, a.bool_values, indices, mode, outer, extent, inner, count)
    result.set_shape(dims)
    return result^
