"""NumPy reductions over all atoms or a single signed axis in C order."""

from std.collections import List
from std.math import isnan, nan
from std.memory import bitcast

from ._noun_storage import _validate_bool, _validate_int64
from ._numpy_layout import _axis, _output_size, _owned_array, _validate_float64
from ._pairwise_sum import _Float64Source, _ListSource, _pairwise_sum
from .nouns import Noun


def _source_axis_sum[S: _Float64Source](
    source: S, start: Int, extent: Int, inner: Int,
) -> Float64:
    if inner == 1:
        return 0.0 + _pairwise_sum(source, start, extent)
    var total = Float64(0.0)
    for coordinate in range(extent):
        total += source.at(start + coordinate * inner)
    return total


trait _Reduction:
    comptime accepts_scalar_axis: Bool

    def scalar(self, value: Float64) -> Float64:
        ...

    def lane(self, values: List[Float64], start: Int, extent: Int, inner: Int) -> Float64:
        ...


@fieldwise_init
struct _Sum[mean: Bool](_Reduction):
    comptime accepts_scalar_axis = not Self.mean

    def scalar(self, value: Float64) -> Float64:
        return 0.0 + value

    def lane(self, values: List[Float64], start: Int, extent: Int, inner: Int) -> Float64:
        return Self.source_lane(_ListSource(values), start, extent, inner)

    @staticmethod
    def source_lane[S: _Float64Source](
        source: S, start: Int, extent: Int, inner: Int,
    ) -> Float64:
        var total = _source_axis_sum(source, start, extent, inner)
        comptime if Self.mean:
            return total / Float64(extent) if extent else nan[DType.float64]()
        else:
            return total


@fieldwise_init
struct _Product(_Reduction):
    comptime accepts_scalar_axis = True

    def scalar(self, value: Float64) -> Float64:
        return 1.0 * value

    def lane(self, values: List[Float64], start: Int, extent: Int, inner: Int) -> Float64:
        return Self.source_lane(_ListSource(values), start, extent, inner)

    @staticmethod
    def source_lane[S: _Float64Source](
        source: S, start: Int, extent: Int, inner: Int,
    ) -> Float64:
        var total = Float64(1.0)
        for coordinate in range(extent):
            total *= source.at(start + coordinate * inner)
        return total


def _reduce[Op: _Reduction](op: Op, y: Noun, axis: Optional[Int], keepdims: Bool) raises -> Noun:
    _validate_float64(y)
    if y.is_scalar():
        if axis:
            _ = _axis(1 if Op.accepts_scalar_axis else 0, axis.value())
        return Noun(op.scalar(y.float_value))
    if not axis:
        var result = Noun(op.lane(y.float_values, 0, y.length(), 1))
        if keepdims:
            result.set_shape(List[Int](length=y.rank, fill=1))
        return result^

    var lanes = _AxisLanes(y, axis.value(), keepdims)
    if not len(lanes.dims):
        return Noun(op.lane(y.float_values, 0, lanes.extent, 1))
    var data = List[Float64](capacity=lanes.count)
    for flat in range(lanes.count):
        data.append(op.lane(y.float_values, lanes.start(flat), lanes.extent, lanes.inner))
    return _owned_array(data^, lanes.dims)


struct _AxisLanes:
    var dims: List[Int]
    var extent: Int
    var count: Int
    var inner: Int

    def __init__(out self, y: Noun, axis: Int, keepdims: Bool) raises:
        var selected = _axis(y.rank, axis)
        self.dims = List[Int](capacity=y.rank)
        for i in range(y.rank):
            if i != selected:
                self.dims.append(y._axis_length(i))
            elif keepdims:
                self.dims.append(1)
        self.extent = y._axis_length(selected)
        self.count = _output_size(self.dims)
        self.inner = 1
        # Empty outputs may have trailing dimensions whose product overflows.
        if self.count:
            for i in range(selected + 1, y.rank):
                self.inner *= y._axis_length(i)

    @always_inline
    def start(self, flat: Int) -> Int:
        return (flat // self.inner) * self.extent * self.inner + flat % self.inner


def _integer_lane[product: Bool, T: Intable & ImplicitlyCopyable & Deinitable](
    data: List[T], start: Int, extent: Int, inner: Int,
) -> Int:
    var total = UInt64(1 if product else 0)
    for i in range(extent):
        var atom = UInt64(Int(data[start + i * inner]))
        comptime if product:
            total *= atom
        else:
            total += atom
    return Int(bitcast[DType.int64](total))


def _integer_reduce[product: Bool, T: Intable & ImplicitlyCopyable & Deinitable](
    y: Noun, scalar: T, data: List[T], axis: Optional[Int], keepdims: Bool,
) raises -> Noun:
    if y.is_scalar():
        if axis:
            _ = _axis(1, axis.value())
        return Noun(Int(scalar))
    if not axis:
        var result = Noun(_integer_lane[product](data, 0, len(data), 1))
        if keepdims:
            result.set_shape(List[Int](length=y.rank, fill=1))
        return result^
    var lanes = _AxisLanes(y, axis.value(), keepdims)
    if not len(lanes.dims):
        return Noun(_integer_lane[product](data, 0, lanes.extent, 1))
    var out_data = List[Int](capacity=lanes.count)
    for flat in range(lanes.count):
        out_data.append(_integer_lane[product](data, lanes.start(flat), lanes.extent, lanes.inner))
    return _owned_array(out_data^, lanes.dims)


def _integral[product: Bool](y: Noun, axis: Optional[Int], keepdims: Bool) raises -> Noun:
    if y.is_int():
        _validate_int64(y)
        return _integer_reduce[product](y, y.int_value, y.int_values, axis, keepdims)
    _validate_bool(y)
    return _integer_reduce[product](y, y.bool_value, y.bool_values, axis, keepdims)


def numpy_sum(y: Noun) raises -> Noun:
    """Sum all atoms. Bool counts and wrapping Int64 sums return Int64."""
    return numpy_sum(y, None, keepdims=False)


def numpy_sum(y: Noun, axis: Int) raises -> Noun:
    """Sum one signed axis. Scalars accept axes 0 and -1."""
    return numpy_sum(y, axis, keepdims=False)


def numpy_sum(y: Noun, axis: Optional[Int] = None, *, keepdims: Bool) raises -> Noun:
    """Optionally retain reduced axes at length one."""
    if not y.is_float64():
        return _integral[False](y, axis, keepdims)
    return _reduce(_Sum[False](), y, axis, keepdims)


def numpy_mean(y: Noun, axis: Optional[Int] = None, *, keepdims: Bool = False) raises -> Noun:
    """Average all atoms or one axis. The mean of an empty lane is NaN."""
    return _reduce(_Sum[True](), y, axis, keepdims)


def numpy_prod(y: Noun, axis: Optional[Int] = None, *, keepdims: Bool = False) raises -> Noun:
    """Multiply all atoms or each axis lane in order, with empty product one."""
    if not y.is_float64():
        return _integral[True](y, axis, keepdims)
    return _reduce(_Product(), y, axis, keepdims)


struct _NaNsAsZero[origin: Origin[mut=False]](_Float64Source):
    var source: _ListSource[Self.origin]

    def __init__(out self, ref[Self.origin] values: List[Float64]):
        self.source = _ListSource(values)

    def at(self, index: Int) -> Float64:
        var value = self.source.at(index)
        return 0.0 if isnan(value) else value


@fieldwise_init
struct _NanSum[mean: Bool](_Reduction):
    comptime accepts_scalar_axis = True

    def scalar(self, value: Float64) -> Float64:
        if isnan(value):
            return nan[DType.float64]() if Self.mean else 0.0
        return 0.0 + value

    def lane(self, values: List[Float64], start: Int, extent: Int, inner: Int) -> Float64:
        # Replacing each NaN in place in the reduction tree preserves grouping.
        var total = _source_axis_sum(_NaNsAsZero(values), start, extent, inner)
        comptime if Self.mean:
            var count = 0
            for coordinate in range(extent):
                count += Int(not isnan(values[start + coordinate * inner]))
            return total / Float64(count) if count else nan[DType.float64]()
        else:
            return total


def numpy_nansum(y: Noun, axis: Optional[Int] = None, *, keepdims: Bool = False) raises -> Noun:
    """Sum non-NaN values. The empty sum and all-NaN lanes are positive zero."""
    if not y.is_float64():
        return numpy_sum(y, axis, keepdims=keepdims)
    return _reduce(_NanSum[False](), y, axis, keepdims)


@fieldwise_init
struct _Nanprod(_Reduction):
    comptime accepts_scalar_axis = True

    def scalar(self, value: Float64) -> Float64:
        if isnan(value):
            return 1.0
        return 1.0 * value

    def lane(self, values: List[Float64], start: Int, extent: Int, inner: Int) -> Float64:
        var total = Float64(1.0)
        for coordinate in range(extent):
            var value = values[start + coordinate * inner]
            if not isnan(value):
                total *= value
        return total


def numpy_nanprod(y: Noun, axis: Optional[Int] = None, *, keepdims: Bool = False) raises -> Noun:
    """Multiply non-NaN values. The empty product and all-NaN lanes are one."""
    if not y.is_float64():
        return numpy_prod(y, axis, keepdims=keepdims)
    return _reduce(_Nanprod(), y, axis, keepdims)


def numpy_nanmean(y: Noun, axis: Optional[Int] = None, *, keepdims: Bool = False) raises -> Noun:
    """Average non-NaN values. Empty and all-NaN lanes are quiet NaN."""
    return _reduce(_NanSum[True](), y, axis, keepdims)
