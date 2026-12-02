"""Gather one index vector per data lane, with broadcasting on the other axes."""

from std.collections import List
from std.sys import size_of

from ._atomic import _empty
from ._noun_storage import _validate_int64, _validate_owned
from ._numpy_layout import _axis, _numpy_shape_size
from .nouns import Noun
from .numpy_take import numpy_take


@fieldwise_init
struct _LaneAxis(ImplicitlyCopyable):
    var extent: Int
    var data_stride: Int
    var index_stride: Int
    var output_stride: Int


def _gather_lanes[T: ImplicitlyCopyable & Deinitable](
    data: List[T], indices: List[Int], axes: List[_LaneAxis], selected: _LaneAxis,
    data_extent: Int, count: Int, fill: T,
) raises -> List[T]:
    var result = List[T](length=count, fill=fill)
    var coords = List[Int](length=len(axes), fill=0)
    var base = 0
    var index_base = 0
    var out_base = 0
    for _ in range(count // selected.extent):
        for j in range(selected.extent):
            var ix = indices[index_base + j * selected.index_stride]
            if ix < -data_extent or ix >= data_extent:
                raise Error("numpy_take_along_axis index " + String(ix) + " out of bounds for size " + String(data_extent))
            if ix < 0:
                ix += data_extent
            result[out_base + j * selected.output_stride] = data[base + ix * selected.data_stride]
        # Advance once per complete lane. Broadcast inputs have zero stride.
        for k in range(len(axes)):
            var dim = axes[k]
            if coords[k] + 1 < dim.extent:
                coords[k] += 1
                base += dim.data_stride
                index_base += dim.index_stride
                out_base += dim.output_stride
                break
            base -= coords[k] * dim.data_stride
            index_base -= coords[k] * dim.index_stride
            out_base -= coords[k] * dim.output_stride
            coords[k] = 0
    return result^


def numpy_take_along_axis(a: Noun, indices: Noun, axis: Optional[Int] = -1) raises -> Noun:
    """Gather with owned Int64 indices along a signed axis. None flattens the data."""
    if not axis:
        if indices.rank != 1:
            raise Error("numpy_take_along_axis with axis=None requires one-dimensional indices")
        return numpy_take(a, indices)

    _validate_owned(a)
    _validate_int64(indices)
    var selected = _axis(a.rank, axis.value())
    if a.rank != indices.rank:
        raise Error("numpy_take_along_axis requires equal input and index ranks")
    var source_dims = a.dims()
    var index_dims = indices.dims()
    var width = size_of[Bool]() if a.is_bool() else size_of[Float64]()
    _ = _numpy_shape_size["numpy_take_along_axis"](source_dims, width)
    _ = _numpy_shape_size["numpy_take_along_axis"](index_dims, size_of[Int]())
    var dims = index_dims.copy()
    for k in range(len(dims)):
        if k != selected and source_dims[k] != 1:
            if dims[k] != 1 and dims[k] != source_dims[k]:
                raise Error("numpy_take_along_axis broadcast shape mismatch")
            dims[k] = source_dims[k]
    var count = _numpy_shape_size["numpy_take_along_axis"](dims, width)
    var out = _empty(a.dtype)
    if count:
        var extent = source_dims[selected]
        if extent == 0:
            raise Error("cannot take from an empty axis")
        var axes = List[_LaneAxis]()
        var data_stride = 1
        var index_stride = 1
        var output_stride = 1
        var lane = _LaneAxis(0, 0, 0, 0)
        for k in range(len(dims) - 1, -1, -1):
            if k == selected:
                lane = _LaneAxis(dims[k], data_stride, index_stride, output_stride)
            elif dims[k] > 1:
                axes.append(_LaneAxis(dims[k], data_stride if source_dims[k] > 1 else 0,
                                      index_stride if index_dims[k] > 1 else 0, output_stride))
            data_stride *= source_dims[k]
            index_stride *= index_dims[k]
            output_stride *= dims[k]
        if a.is_int():
            out.int_values = _gather_lanes(a.int_values, indices.int_values, axes, lane, extent, count, 0)
        elif a.is_bool():
            out.bool_values = _gather_lanes(a.bool_values, indices.int_values, axes, lane, extent, count, False)
        else:
            out.float_values = _gather_lanes(a.float_values, indices.int_values, axes, lane, extent, count, Float64(0))
    out.set_shape(dims)
    return out^
