"""Gather Float64 atoms or axis slices with owned Int64 indices."""

from std.collections import List
from std.sys import size_of

from ._numpy_layout import _axis, _numpy_shape_size, _owned_array, _validate_float64, _validate_int64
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


def numpy_take(
    a: Noun, indices: Noun, axis: Optional[Int] = None, *, mode: NumpyTakeMode = NumpyTakeMode.RAISE,
) raises -> Noun:
    """Gather from row-major flattened data or replace one signed axis with the index shape.

    Data must be Float64 and indices must be Int64. RAISE accepts in-bounds
    negative indices, WRAP reduces modulo the axis length, and CLIP maps all
    negative indices to zero. Scalar data behaves as a vector of length one.
    """
    _validate_float64(a)
    _validate_int64(indices)
    if mode != NumpyTakeMode.RAISE and mode != NumpyTakeMode.WRAP and mode != NumpyTakeMode.CLIP:
        raise Error("unknown NumPy take mode")

    var source_dims = a.dims()
    var index_dims = indices.dims()
    _ = _numpy_shape_size["numpy_take"](source_dims, size_of[Float64]())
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

    var count = _numpy_shape_size["numpy_take"](dims, size_of[Float64]())
    if count and extent == 0:
        raise Error("cannot do a non-empty take from an empty axis")
    # NumPy visits indices for a zero-width trailing block, but skips them
    # when a leading extent is zero. Validate once before reserving the result.
    if outer and mode == NumpyTakeMode.RAISE:
        for j in range(indices.length()):
            var index = _index_at(indices, j)
            if index < -extent or index >= extent:
                raise Error("numpy_take index " + String(index) + " out of bounds for size " + String(extent))
    if count == 0:
        return _owned_array(List[Float64](), dims)

    var out = List[Float64](capacity=count)
    for i in range(outer):
        for j in range(indices.length()):
            var index = _normalize(_index_at(indices, j), extent, mode)
            var start = (i * extent + index) * inner
            for k in range(inner):
                out.append(a.float_value if a.is_scalar() else a.float_values[start + k])
    return _owned_array(out^, dims)
