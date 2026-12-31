"""NumPy truth reductions for owned Bool, Int64 and Float64 nouns."""

from std.collections import List
from std.memory import bitcast
from std.sys import size_of

from ._noun_storage import _validate_owned
from ._numpy_layout import _axis, _numpy_shape_size
from .nouns import Noun, VECTOR_RANK


struct _Truth:
    comptime ANY = 0
    comptime ALL = 1
    comptime COUNT = 2


@no_inline
def _zero_bits(bits: UInt64) -> Bool:
    # Keep the scalar test in integer registers. The optimizer can turn
    # a floating input's masked comparison into fcmp, which signals on sNaN.
    return (bits & 0x7fffffffffffffff) == 0


@always_inline
def _float_truth(value: Float64) -> Bool:
    # Both signs of zero are false. NaNs, including signaling NaNs, are true.
    return (bitcast[DType.uint64](value) & 0x7fffffffffffffff) != 0


@always_inline
def _int_truth(value: Int) -> Bool:
    return value != 0


@always_inline
def _bool_truth(value: Bool) -> Bool:
    return value


def _lane[kind: Int, T: ImplicitlyCopyable & Deinitable, test: def(T) thin -> Bool](
    data: List[T], start: Int, extent: Int, stride: Int,
) -> Int:
    # The predicate is total. Short-circuiting a fallible map could hide a later error.
    var count = 0
    for k in range(extent):
        var value = test(data[start + k * stride])
        comptime if kind == _Truth.ANY:
            if value:
                return 1
        elif kind == _Truth.ALL:
            if not value:
                return 0
        else:
            count += Int(value)
    comptime if kind == _Truth.ALL:
        return 1
    else:
        return count


def _scalar[kind: Int](value: Int) -> Noun:
    comptime if kind == _Truth.COUNT:
        return Noun(value)
    else:
        return Noun(value != 0)


def _constant_truth[kind: Int, value: Bool](extent: Int) -> Int:
    comptime if kind == _Truth.ANY:
        return Int(value and extent != 0)
    elif kind == _Truth.ALL:
        return Int(value or extent == 0)
    else:
        return extent if value else 0


def _reduce[
    kind: Int, T: ImplicitlyCopyable & Deinitable, test: def(T) thin -> Bool,
    constant: Optional[Bool] = None,
](
    y: Noun, scalar: T, data: List[T], axis: Optional[Int], keepdims: Bool,
) raises -> Noun:
    # The caller validates storage and input byte width. A constant producer
    # supplies its Boolean scalar and takes the lane extent from its signed axis.
    if y.is_scalar():
        if axis:
            _ = _axis(1, axis.value())
        return _scalar[kind](Int(test(scalar)))

    var dims = List[Int]()
    var extent = len(data)
    var selected = -1
    if axis:
        selected = _axis(y.rank, axis.value())
        extent = y._axis_length(selected)
        for k in range(y.rank):
            if k != selected:
                dims.append(y._axis_length(k))
            elif keepdims:
                dims.append(1)
    elif keepdims:
        dims = List[Int](length=y.rank, fill=1)
    if len(dims) == 0:
        comptime if constant:
            return _scalar[kind](_constant_truth[kind, constant.value()](extent))
        else:
            return _scalar[kind](_lane[kind, T, test](data, 0, extent, 1))

    comptime item_bytes = size_of[Int]() if kind == _Truth.COUNT else size_of[Bool]()
    var count = _numpy_shape_size["numpy truth result"](dims, item_bytes)
    var out = _scalar[kind](0)
    out.rank = VECTOR_RANK
    comptime if constant:
        var reduced = _constant_truth[kind, constant.value()](extent)
        comptime if kind == _Truth.COUNT:
            out.int_values = List[Int](length=count, fill=reduced)
        else:
            out.bool_values = List[Bool](length=count, fill=Bool(reduced))
    else:
        if count:
            var inner = 1
            if selected >= 0:
                for k in range(selected + 1, y.rank):
                    inner *= y._axis_length(k)
            comptime if kind == _Truth.COUNT:
                out.int_values.reserve(count)
            else:
                out.bool_values.reserve(count)
            for i in range(count):
                var start = (i // inner) * extent * inner + i % inner
                var result = _lane[kind, T, test](data, start, extent, inner)
                comptime if kind == _Truth.COUNT:
                    out.int_values.append(result)
                else:
                    out.bool_values.append(result != 0)
    out.set_shape(dims)
    return out^


def _validate_truth_input(y: Noun) raises:
    _validate_owned(y)
    if y.rank > VECTOR_RANK:
        var width = size_of[Bool]() if y.is_bool() else size_of[Float64]()
        _ = _numpy_shape_size["numpy truth input"](y._dimensions, width)


def _truth[kind: Int](y: Noun, axis: Optional[Int], keepdims: Bool) raises -> Noun:
    _validate_truth_input(y)
    if y.is_float64():
        if y.is_scalar():
            if axis:
                _ = _axis(1, axis.value())
            return _scalar[kind](Int(not _zero_bits(bitcast[DType.uint64](y.float_value))))
        return _reduce[kind, Float64, _float_truth](y, y.float_value, y.float_values, axis, keepdims)
    if y.is_int():
        return _reduce[kind, Int, _int_truth](y, y.int_value, y.int_values, axis, keepdims)
    return _reduce[kind, Bool, _bool_truth](y, y.bool_value, y.bool_values, axis, keepdims)


def numpy_any(y: Noun, axis: Optional[Int] = None, *, keepdims: Bool = False) raises -> Noun:
    """Return whether any value is nonzero over all atoms or one signed axis."""
    return _truth[_Truth.ANY](y, axis, keepdims)


def numpy_all(y: Noun, axis: Optional[Int] = None, *, keepdims: Bool = False) raises -> Noun:
    """Return whether every value is nonzero over all atoms or one signed axis."""
    return _truth[_Truth.ALL](y, axis, keepdims)


def numpy_count_nonzero(y: Noun, axis: Optional[Int] = None, *, keepdims: Bool = False) raises -> Noun:
    """Count nonzero values as Int64 over all atoms or one signed axis."""
    return _truth[_Truth.COUNT](y, axis, keepdims)
