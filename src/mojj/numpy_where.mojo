"""Three-argument NumPy selection over trailing-axis broadcasts."""

from std.collections import List
from std.sys import size_of

from ._numpy_layout import _numpy_shape_size, _validate_bool, _validate_float64, _validate_int64
from .nouns import Noun, VECTOR_RANK


def _extent(y: Noun, rank: Int, axis: Int) -> Int:
    var local = axis - (rank - y.rank)
    return y._axis_length(local) if local >= 0 else 1


def _merge(a: Int, b: Int) raises -> Int:
    if a == 1:
        return b
    if b != 1 and a != b:
        raise Error("numpy_where broadcast shape mismatch")
    return a


@fieldwise_init
struct _Axis(ImplicitlyCopyable):
    var extent: Int
    var condition_stride: Int
    var x_stride: Int
    var y_stride: Int


def _strides(c: Noun, x: Noun, y: Noun, dims: List[Int]) -> List[_Axis]:
    # Innermost first. Each retained axis has at least two coordinates, so
    # advancing the multidimensional counter takes amortized constant work.
    var axes = List[_Axis]()
    var cs = 1
    var xs = 1
    var ys = 1
    for axis in range(len(dims) - 1, -1, -1):
        var dim = dims[axis]
        if dim == 1:
            continue
        var nc = _extent(c, len(dims), axis)
        var nx = _extent(x, len(dims), axis)
        var ny = _extent(y, len(dims), axis)
        axes.append(_Axis(dim, cs if nc != 1 else 0, xs if nx != 1 else 0, ys if ny != 1 else 0))
        cs *= nc
        xs *= nx
        ys *= ny
    return axes^


def _select[T: ImplicitlyCopyable & Deinitable](
    c: Noun, x_scalar: T, x: List[T], y_scalar: T, y: List[T],
    axes: List[_Axis], count: Int,
) -> List[T]:
    var out = List[T](capacity=count)
    var coords = List[Int](length=len(axes), fill=0)
    var ci = 0
    var xi = 0
    var yi = 0
    for _ in range(count):
        var pick_x = c.bool_value if c.is_scalar() else c.bool_values[ci]
        if pick_x:
            out.append(x_scalar if len(x) == 0 else x[xi])
        else:
            out.append(y_scalar if len(y) == 0 else y[yi])
        for k in range(len(axes)):
            var axis = axes[k]
            if coords[k] + 1 < axis.extent:
                coords[k] += 1
                ci += axis.condition_stride
                xi += axis.x_stride
                yi += axis.y_stride
                break
            ci -= coords[k] * axis.condition_stride
            xi -= coords[k] * axis.x_stride
            yi -= coords[k] * axis.y_stride
            coords[k] = 0
    return out^


def numpy_where(condition: Noun, x: Noun, y: Noun) raises -> Noun:
    """Select from matching Float64, Int64, or Bool choices using a Bool condition.

    All three shapes broadcast on trailing axes. Float64 selections copy the
    underlying value, including the sign and payload of a signaling NaN.
    """
    _validate_bool(condition)
    if x.is_bool() and y.is_bool():
        _validate_bool(x)
        _validate_bool(y)
    elif x.is_int() and y.is_int():
        _validate_int64(x)
        _validate_int64(y)
    elif x.is_float64() and y.is_float64():
        _validate_float64(x)
        _validate_float64(y)
    else:
        raise Error("numpy_where choices require matching Float64, Int64, or Bool nouns")
    var rank = max(condition.rank, max(x.rank, y.rank))
    if rank == 0:
        return x.copy() if condition.bool_value else y.copy()
    var dims = List[Int](capacity=rank)
    for axis in range(rank):
        var choices = _merge(_extent(x, rank, axis), _extent(y, rank, axis))
        dims.append(_merge(_extent(condition, rank, axis), choices))
    var item_bytes = size_of[Bool]() if x.is_bool() else size_of[Float64]()
    var count = _numpy_shape_size["numpy_where"](dims, item_bytes)
    var out: Noun
    if x.is_bool():
        out = Noun(False)
    elif x.is_int():
        out = Noun(0)
    else:
        out = Noun(0.)
    out.rank = VECTOR_RANK
    if count:
        var axes = _strides(condition, x, y, dims)
        if x.is_bool():
            out.bool_values = _select[Bool](condition, x.bool_value, x.bool_values, y.bool_value, y.bool_values, axes, count)
        elif x.is_int():
            out.int_values = _select[Int](condition, x.int_value, x.int_values, y.int_value, y.int_values, axes, count)
        else:
            out.float_values = _select[Float64](condition, x.float_value, x.float_values, y.float_value, y.float_values, axes, count)
    out.set_shape(dims)
    return out^
