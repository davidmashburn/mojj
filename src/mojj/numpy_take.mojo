"""Gather Bool, Int64 or Float64 atoms or axis slices into owned storage."""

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


def _normalize(index: Int, extent: Int, mode: NumpyTakeMode) raises -> Int:
    if mode == NumpyTakeMode.WRAP:
        return index % extent
    if mode == NumpyTakeMode.CLIP:
        return min(max(index, 0), extent - 1)
    if index < -extent or index >= extent:
        raise Error("numpy_take index " + String(index) + " out of bounds for size " + String(extent))
    return extent + index if index < 0 else index


@fieldwise_init
struct _TakeReader[T: ImplicitlyCopyable & Deinitable, origin: Origin[mut=False]](ImplicitlyCopyable):
    """Read validated contiguous storage, or an inline scalar with no buffer.

    Callers validate shape and storage before constructing a reader. Empty
    arrays also have no buffer; the checked gather never reads their scalar.
    """

    var scalar: Self.T
    var values: Optional[Pointer[Self.T, Self.origin]]

    def __init__(out self, scalar: Self.T, values: Pointer[Self.T, Self.origin], buffered: Int):
        self.scalar = scalar
        self.values = values if buffered else None

    def at(self, index: Int) -> Self.T:
        return self.values.value()[unsafe_offset=index] if self.values else self.scalar


def _gather[
    T: ImplicitlyCopyable & Deinitable, a: Origin[mut=False], b: Origin[mut=False],
](
    source: _TakeReader[T, a], indices: _TakeReader[Int, b], index_count: Int, mode: NumpyTakeMode,
    outer: Int, extent: Int, inner: Int, count: Int,
) raises -> List[T]:
    if count and extent == 0:
        raise Error("cannot do a non-empty take from an empty axis")
    # NumPy visits indices for a zero-width trailing block, but skips them
    # when a leading extent is zero. Validate before reserving the result.
    if outer and mode == NumpyTakeMode.RAISE:
        for j in range(index_count):
            _ = _normalize(indices.at(j), extent, mode)
    if count == 0:
        return List[T]()
    if not source.values:
        # Only a scalar source can have a nonempty result and no vector storage.
        return List[T](length=count, fill=source.scalar)
    var out = List[T](capacity=count)
    for i in range(outer):
        for j in range(index_count):
            # Borrowed indices can change after the validation pass. Check the
            # fetched value again before using it as a source-buffer offset.
            var index = _normalize(indices.at(j), extent, mode)
            var start = (i * extent + index) * inner
            for k in range(inner):
                out.append(source.at(start + k))
    return out^


def _take_shapes(
    a: Noun, indices: Noun, mode: NumpyTakeMode,
) raises -> Tuple[List[Int], List[Int]]:
    """Check storage and NumPy limits before either implementation gathers."""
    _validate_owned(a)
    _validate_int64(indices)
    if mode != NumpyTakeMode.RAISE and mode != NumpyTakeMode.WRAP and mode != NumpyTakeMode.CLIP:
        raise Error("unknown NumPy take mode")

    var source_dims = a.dims()
    var index_dims = indices.dims()
    var width = size_of[Bool]() if a.is_bool() else size_of[Float64]()
    _ = _numpy_shape_size["numpy_take"](source_dims, width)
    _ = _numpy_shape_size["numpy_take"](index_dims, size_of[Int]())
    return (source_dims^, index_dims^)


def numpy_take(
    a: Noun, indices: Noun, axis: Optional[Int] = None, *, mode: NumpyTakeMode = NumpyTakeMode.RAISE,
) raises -> Noun:
    """Gather from row-major flattened data or replace one signed axis with the index shape.

    The result preserves the input dtype. Indices must be Int64. RAISE accepts in-bounds
    negative indices, WRAP reduces modulo the axis length, and CLIP maps all
    negative indices to zero. Scalar data behaves as a vector of length one.
    """
    var shapes = _take_shapes(a, indices, mode)
    ref source_dims = shapes[0]
    var width = size_of[Bool]() if a.is_bool() else size_of[Float64]()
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
    for size in shapes[1]:
        dims.append(size)
    for i in range(selected + 1, len(source_dims)):
        dims.append(source_dims[i])
        inner *= source_dims[i]

    var count = _numpy_shape_size["numpy_take"](dims, width)
    var index_reader = _TakeReader(indices.int_value, indices.int_values.unsafe_ptr(), len(indices.int_values))
    var result = _empty(a.dtype)
    if a.is_float64():
        var source = _TakeReader(a.float_value, a.float_values.unsafe_ptr(), len(a.float_values))
        result.float_values = _gather(source, index_reader, indices.length(), mode, outer, extent, inner, count)
    elif a.is_int():
        var source = _TakeReader(a.int_value, a.int_values.unsafe_ptr(), len(a.int_values))
        result.int_values = _gather(source, index_reader, indices.length(), mode, outer, extent, inner, count)
    else:
        var source = _TakeReader(a.bool_value, a.bool_values.unsafe_ptr(), len(a.bool_values))
        result.bool_values = _gather(source, index_reader, indices.length(), mode, outer, extent, inner, count)
    result.set_shape(dims)
    return result^
