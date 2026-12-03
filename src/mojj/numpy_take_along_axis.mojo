"""Gather one index vector per data lane, with broadcasting on the other axes."""

from std.collections import List
from std.sys import size_of

from ._atomic import _empty
from ._noun_storage import _validate_int64, _validate_owned
from ._numpy_layout import _axis, _numpy_shape_size
from .nouns import Noun
from .numpy_take import _TakeReader, numpy_take


@fieldwise_init
struct _LaneAxis(ImplicitlyCopyable):
    var extent: Int
    var data_stride: Int
    var index_stride: Int
    var output_stride: Int


def _gather_lanes[
    T: ImplicitlyCopyable & Deinitable, a: Origin[mut=False], b: Origin[mut=False],
](
    data: _TakeReader[T, a], indices: _TakeReader[Int, b], axes: List[_LaneAxis], selected: _LaneAxis,
    data_extent: Int, count: Int, fill: T,
) raises -> List[T]:
    var result = List[T](length=count, fill=fill)
    var coords = List[Int](length=len(axes), fill=0)
    var base = 0
    var index_base = 0
    var out_base = 0
    for _ in range(count // selected.extent):
        for j in range(selected.extent):
            # A borrowed index can change: check this exact fetched value
            # before using it in source-address arithmetic.
            var ix = indices.at(index_base + j * selected.index_stride)
            if ix < -data_extent or ix >= data_extent:
                raise Error("numpy_take_along_axis index " + String(ix) + " out of bounds for size " + String(data_extent))
            if ix < 0:
                ix += data_extent
            result[out_base + j * selected.output_stride] = data.at(base + ix * selected.data_stride)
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


struct _AlongAxisPlan(Copyable, Movable):
    """One checked broadcast/lane layout for owned and borrowed readers."""

    var dims: List[Int]
    var axes: List[_LaneAxis]
    var lane: _LaneAxis
    var extent: Int
    var count: Int

    def __init__(out self, source_dims: List[Int], index_dims: List[Int], axis: Int, width: Int) raises:
        var selected = _axis(len(source_dims), axis)
        if len(source_dims) != len(index_dims):
            raise Error("numpy_take_along_axis requires equal input and index ranks")
        _ = _numpy_shape_size["numpy_take_along_axis"](source_dims, width)
        _ = _numpy_shape_size["numpy_take_along_axis"](index_dims, size_of[Int]())
        self.dims = index_dims.copy()
        for k in range(len(self.dims)):
            if k != selected and source_dims[k] != 1:
                if self.dims[k] != 1 and self.dims[k] != source_dims[k]:
                    raise Error("numpy_take_along_axis broadcast shape mismatch")
                self.dims[k] = source_dims[k]
        self.count = _numpy_shape_size["numpy_take_along_axis"](self.dims, width)
        self.extent = source_dims[selected]
        self.axes = List[_LaneAxis]()
        self.lane = _LaneAxis(0, 0, 0, 0)
        if self.count == 0:
            return
        if self.extent == 0:
            raise Error("cannot take from an empty axis")
        var data_stride = 1
        var index_stride = 1
        var output_stride = 1
        for k in range(len(self.dims) - 1, -1, -1):
            if k == selected:
                self.lane = _LaneAxis(self.dims[k], data_stride, index_stride, output_stride)
            elif self.dims[k] > 1:
                self.axes.append(_LaneAxis(self.dims[k], data_stride if source_dims[k] > 1 else 0,
                                           index_stride if index_dims[k] > 1 else 0, output_stride))
            data_stride *= source_dims[k]
            index_stride *= index_dims[k]
            output_stride *= self.dims[k]

    def gather[T: ImplicitlyCopyable & Deinitable, a: Origin[mut=False], b: Origin[mut=False]](
        self, data: _TakeReader[T, a], indices: _TakeReader[Int, b], fill: T,
    ) raises -> List[T]:
        if self.count == 0:
            return List[T]()
        return _gather_lanes(data, indices, self.axes, self.lane, self.extent, self.count, fill)


def numpy_take_along_axis(a: Noun, indices: Noun, axis: Optional[Int] = -1) raises -> Noun:
    """Gather with owned Int64 indices along a signed axis. None flattens the data."""
    if not axis:
        if indices.rank != 1:
            raise Error("numpy_take_along_axis with axis=None requires one-dimensional indices")
        return numpy_take(a, indices)

    _validate_owned(a)
    _validate_int64(indices)
    var width = size_of[Bool]() if a.is_bool() else size_of[Float64]()
    var plan = _AlongAxisPlan(a.dims(), indices.dims(), axis.value(), width)
    var out = _empty(a.dtype)
    if plan.count:
        var index_reader = _TakeReader(indices.int_value, indices.int_values.unsafe_ptr(), len(indices.int_values))
        if a.is_int():
            var data = _TakeReader(a.int_value, a.int_values.unsafe_ptr(), len(a.int_values))
            out.int_values = plan.gather(data, index_reader, 0)
        elif a.is_bool():
            var data = _TakeReader(a.bool_value, a.bool_values.unsafe_ptr(), len(a.bool_values))
            out.bool_values = plan.gather(data, index_reader, False)
        else:
            var data = _TakeReader(a.float_value, a.float_values.unsafe_ptr(), len(a.float_values))
            out.float_values = plan.gather(data, index_reader, Float64(0))
    out.set_shape(plan.dims)
    return out^
