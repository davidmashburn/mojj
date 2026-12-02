"""Stable ascending value and index sorts over owned Bool, Int64 and Float64 nouns."""

from std.collections import List
from std.sys import size_of

from ._noun_storage import _validate_owned
from ._numpy_layout import _axis, _numpy_shape_size
from .nouns import Noun, VECTOR_RANK
from .numpy_searchsorted import _float_less, _int_less


def _stable_lane[T: ImplicitlyCopyable & Deinitable, less: def(T, T) thin -> Bool](
    data: List[T], start: Int, stride: Int, mut order: List[Int], mut work: List[Int],
):
    var extent = len(order)
    for i in range(extent):
        order[i] = i
    # Insertion-sort short runs before merging their original indices.
    var width = 16
    for lo in range(0, extent, width):
        for i in range(lo + 1, min(lo + width, extent)):
            var j = i
            while j > lo and less(data[start + i * stride], data[start + order[j - 1] * stride]):
                order[j] = order[j - 1]
                j -= 1
            order[j] = i
    while width < extent:
        for lo in range(0, extent, 2 * width):
            var middle = min(lo + width, extent)
            var end = min(middle + width, extent)
            var left = lo
            var right = middle
            for dest in range(lo, end):
                # Taking the left index on equality preserves the original order,
                # including across signed zero and NaN payloads.
                if right < end and (left == middle or less(
                    data[start + order[right] * stride], data[start + order[left] * stride]
                )):
                    work[dest] = order[right]
                    right += 1
                else:
                    work[dest] = order[left]
                    left += 1
        var previous = order^
        order = work^
        work = previous^
        width *= 2


def _sort_lanes[
    indices: Bool, T: ImplicitlyCopyable & Deinitable, less: def(T, T) thin -> Bool,
](data: List[T], extent: Int, stride: Int, mut result: Noun):
    var order = List[Int](length=extent, fill=0)
    var work = List[Int](length=extent, fill=0)
    for block in range(0, len(data), extent * stride):
        for inner in range(stride):
            var start = block + inner
            _stable_lane[T, less](data, start, stride, order, work)
            for i in range(extent):
                var dest = start + i * stride
                comptime if indices:
                    result.int_values[dest] = order[i]
                elif T == Int:
                    result.int_values[dest] = rebind[Int](data[start + order[i] * stride])
                else:
                    result.float_values[dest] = rebind[Float64](data[start + order[i] * stride])


def _bool_lanes[indices: Bool](data: List[Bool], extent: Int, stride: Int, mut result: Noun):
    for block in range(0, len(data), extent * stride):
        for inner in range(stride):
            var start = block + inner
            var false_count = 0
            for i in range(extent):
                false_count += Int(not data[start + i * stride])
            comptime if indices:
                var false_pos = 0
                var true_pos = false_count
                for i in range(extent):
                    if data[start + i * stride]:
                        result.int_values[start + true_pos * stride] = i
                        true_pos += 1
                    else:
                        result.int_values[start + false_pos * stride] = i
                        false_pos += 1
            else:
                for i in range(extent):
                    result.bool_values[start + i * stride] = i >= false_count


def _sort[indices: Bool](y: Noun, axis: Optional[Int]) raises -> Noun:
    _validate_owned(y)
    var dims = y.dims()
    var width = size_of[Bool]() if y.is_bool() else size_of[Float64]()
    _ = _numpy_shape_size["numpy sort input"](dims, width)
    # NumPy's argsort promotes a scalar to a vector before checking the axis.
    var rank = max(1, y.rank) if indices else y.rank
    var selected = _axis(rank, axis.value()) if axis else 0
    if not axis or y.is_scalar():
        dims = [y.length()]
    comptime if indices:
        _ = _numpy_shape_size["numpy argsort output"](dims, size_of[Int]())
    var result: Noun
    comptime if indices:
        result = Noun(0)
        result.rank = VECTOR_RANK
        result.int_values = List[Int](length=y.length(), fill=0)
    else:
        result = y.copy()
    result.set_shape(dims)
    var extent = dims[selected]
    if y.length() and extent > 1:
        var stride = 1
        for i in range(selected + 1, len(dims)):
            stride *= dims[i]
        if y.is_int():
            _sort_lanes[indices, Int, _int_less](y.int_values, extent, stride, result)
        elif y.is_float64():
            _sort_lanes[indices, Float64, _float_less](y.float_values, extent, stride, result)
        else:
            _bool_lanes[indices](y.bool_values, extent, stride, result)
    return result^


def numpy_sort(y: Noun, axis: Optional[Int] = -1) raises -> Noun:
    """Return an owned stable ascending sort along axis. None flattens in C order."""
    return _sort[False](y, axis)


def numpy_argsort(y: Noun, axis: Optional[Int] = -1) raises -> Noun:
    """Return stable Int64 indices along axis, or flattened indices for None."""
    return _sort[True](y, axis)
