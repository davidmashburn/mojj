"""Owned axis reversals for Bool, Int64 and Float64 nouns."""

from mojj._numpy_layout import _axis
from mojj.nouns import Noun
from mojj.numpy_permutations import _validate


def _reverse[T: ImplicitlyCopyable & Deinitable](mut data: List[T], dims: List[Int], selected: List[Bool]):
    if len(data) < 2:
        return
    var inner = 1
    var axis = len(dims) - 1
    while axis >= 0:
        if not selected[axis]:
            inner *= dims[axis]
            axis -= 1
            continue
        # Reversing adjacent axes together reverses their single flattened coordinate.
        var width = dims[axis]
        axis -= 1
        while axis >= 0 and (selected[axis] or dims[axis] == 1):
            width *= dims[axis]
            axis -= 1
        for base in range(0, len(data), width * inner):
            for left in range(width // 2):
                var lo = base + left * inner
                var hi = base + (width - 1 - left) * inner
                for k in range(inner):
                    var temp = data[lo + k]
                    data[lo + k] = data[hi + k]
                    data[hi + k] = temp
        inner *= width


def _flip(y: Noun, axes: List[Int], all_axes: Bool) raises -> Noun:
    _validate(y)
    var selected = List[Bool](length=y.rank, fill=all_axes)
    for value in axes:
        var axis = _axis(y.rank, value)
        if selected[axis]:
            raise Error("numpy.flip axes must be distinct")
        selected[axis] = True
    var result = y.copy()
    if not y.is_scalar():
        var dims = y.dims()
        if y.is_int():
            _reverse(result.int_values, dims, selected)
        elif y.is_bool():
            _reverse(result.bool_values, dims, selected)
        else:
            _reverse(result.float_values, dims, selected)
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
