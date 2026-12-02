"""Float64 reductions over all atoms or a single signed axis in C order."""

from std.collections import List
from std.math import isnan, nan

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

    var selected = _axis(y.rank, axis.value())
    var input_dims = y.dims()
    var dims = List[Int](capacity=y.rank)
    for i in range(y.rank):
        if i != selected:
            dims.append(input_dims[i])
        elif keepdims:
            dims.append(1)
    var extent = input_dims[selected]
    if len(dims) == 0:
        return Noun(op.lane(y.float_values, 0, extent, 1))
    var count = _output_size(dims)
    var data = List[Float64](capacity=count)
    if count == 0:
        return _owned_array(data^, dims)
    var inner = 1
    for i in range(selected + 1, y.rank):
        inner *= input_dims[i]
    for flat in range(count):
        var start = (flat // inner) * extent * inner + flat % inner
        data.append(op.lane(y.float_values, start, extent, inner))
    return _owned_array(data^, dims)


def numpy_sum(y: Noun) raises -> Noun:
    """Sum all atoms, returning a scalar. The empty sum is positive zero."""
    return _reduce(_Sum[False](), y, None, False)


def numpy_sum(y: Noun, axis: Int) raises -> Noun:
    """Sum one signed axis. Scalars accept axes 0 and -1."""
    return _reduce(_Sum[False](), y, axis, False)


def numpy_sum(y: Noun, axis: Optional[Int] = None, *, keepdims: Bool) raises -> Noun:
    """Optionally retain reduced axes at length one."""
    return _reduce(_Sum[False](), y, axis, keepdims)


def numpy_mean(y: Noun, axis: Optional[Int] = None, *, keepdims: Bool = False) raises -> Noun:
    """Average all atoms or one axis. The mean of an empty lane is NaN."""
    return _reduce(_Sum[True](), y, axis, keepdims)


def numpy_prod(y: Noun, axis: Optional[Int] = None, *, keepdims: Bool = False) raises -> Noun:
    """Multiply all atoms or each axis lane in order, with empty product one."""
    return _reduce(_Product(), y, axis, keepdims)


@fieldwise_init
struct _Nansum(_Reduction):
    comptime accepts_scalar_axis = True

    def scalar(self, value: Float64) -> Float64:
        if isnan(value):
            return 0.0
        return 0.0 + value

    def lane(self, values: List[Float64], start: Int, extent: Int, inner: Int) -> Float64:
        var total = Float64(0.0)
        for coordinate in range(extent):
            var value = values[start + coordinate * inner]
            if not isnan(value):
                total += value
        return total


def numpy_nansum(y: Noun, axis: Optional[Int] = None, *, keepdims: Bool = False) raises -> Noun:
    """Sum finite values, skipping NaNs. The empty sum and all-NaN lanes are positive zero."""
    return _reduce(_Nansum(), y, axis, keepdims)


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
    """Multiply finite values, skipping NaNs. The empty product and all-NaN lanes are one."""
    return _reduce(_Nanprod(), y, axis, keepdims)


@fieldwise_init
struct _Nanmean(_Reduction):
    comptime accepts_scalar_axis = True

    def scalar(self, value: Float64) -> Float64:
        if isnan(value):
            return nan[DType.float64]()
        return 0.0 + value

    def lane(self, values: List[Float64], start: Int, extent: Int, inner: Int) -> Float64:
        var total = Float64(0.0)
        var count = 0
        for coordinate in range(extent):
            var value = values[start + coordinate * inner]
            if not isnan(value):
                total += value
                count += 1
        if count == 0:
            return nan[DType.float64]()
        return total / Float64(count)


def numpy_nanmean(y: Noun, axis: Optional[Int] = None, *, keepdims: Bool = False) raises -> Noun:
    """Average finite values, skipping NaNs. Empty and all-NaN lanes are quiet NaN."""
    return _reduce(_Nanmean(), y, axis, keepdims)
