"""Owned axis reversals for Bool, Int64 and Float64 nouns."""

from mojj._atomic import _empty
from mojj._numpy_layout import _axis
from mojj.nouns import Noun
from mojj.numpy_permutations import _validate


@fieldwise_init
struct _Run(ImplicitlyCopyable):
    var extent: Int
    var stride: Int
    var coordinate: Int


def _gather[T: ImplicitlyCopyable & Deinitable](
    data: List[T], runs: List[_Run], start: Int, zero: T,
) -> List[T]:
    var result = List[T](length=len(data), fill=zero)
    var position = start
    var outer = runs.copy()
    var inner = runs[0]
    for dest in range(0, len(data), inner.extent):
        if inner.stride > 0:
            Span(result)[dest:dest + inner.extent].copy_from(Span(data)[position:position + inner.extent])
        else:
            for j in range(inner.extent):
                result[dest + j] = data[position - j]
        for k in range(1, len(outer)):
            var axis = outer[k]
            if axis.coordinate + 1 < axis.extent:
                outer[k].coordinate += 1
                position += axis.stride
                break
            position -= axis.coordinate * axis.stride
            outer[k].coordinate = 0
    return result^


def _flip(y: Noun, axes: List[Int], all_axes: Bool) raises -> Noun:
    _validate(y)
    var selected = List[Bool](length=y.rank, fill=all_axes)
    for value in axes:
        var axis = _axis(y.rank, value)
        if selected[axis]:
            raise Error("numpy.flip axes must be distinct")
        selected[axis] = True
    if y.length() < 2:
        return y.copy()
    var dims = y.dims()
    var runs = List[_Run](capacity=y.rank)
    var stride = 1
    var start = 0
    var reverse = False
    for k in range(y.rank - 1, -1, -1):
        if dims[k] > 1:
            if selected[k]:
                start += (dims[k] - 1) * stride
            if len(runs) and reverse == selected[k]:
                runs[len(runs) - 1].extent *= dims[k]
            else:
                reverse = selected[k]
                runs.append(_Run(dims[k], -stride if reverse else stride, 0))
            stride *= dims[k]
    if start == 0:
        return y.copy()
    var result = _empty(y.dtype)
    if y.is_int():
        result.int_values = _gather(y.int_values, runs, start, 0)
    elif y.is_bool():
        result.bool_values = _gather(y.bool_values, runs, start, False)
    else:
        result.float_values = _gather(y.float_values, runs, start, Float64(0))
    result.set_shape(dims)
    return result^


def numpy_flip(y: Noun, axis: NoneType = None) raises -> Noun:
    """Reverse all axes by default, or the distinct signed axes given in a list."""
    return _flip(y, [], True)


def numpy_flip(y: Noun, axis: List[Int]) raises -> Noun:
    return _flip(y, axis, False)


def numpy_flip[T: Intable](y: Noun, axis: T) raises -> Noun where T == Int:
    return _flip(y, [Int(axis)], False)


def numpy_flip[*Ts: Movable & Intable](y: Noun, axis: Tuple[*Ts]) raises -> Noun:
    """Reverse the signed axes of an integer tuple, in any order."""
    var axes = List[Int](capacity=len(Ts))
    comptime for i in range(len(Ts)):
        comptime assert Ts[i] == Int, "numpy_flip requires Int axes"
        axes.append(Int(axis[i]))
    return _flip(y, axes, False)


def numpy_flipud(y: Noun) raises -> Noun:
    """Reverse the first axis of an array with at least one dimension."""
    return numpy_flip(y, 0)


def numpy_fliplr(y: Noun) raises -> Noun:
    """Reverse the second axis of an array with at least two dimensions."""
    return numpy_flip(y, 1)
