"""Shape-preserving NumPy classifications on owned real and Boolean nouns."""

from std.collections import List
from std.memory import bitcast
from std.sys import size_of

from ._numpy_layout import _numpy_shape_size, _validate_bool, _validate_float64, _validate_int64
from .nouns import Noun, VECTOR_RANK
from .numpy_truth import _float_truth, _int_truth


struct _Predicate:
    comptime FINITE = 0
    comptime INFINITE = 1
    comptime NAN = 2
    comptime SIGN = 3
    comptime POSITIVE_INFINITY = 4
    comptime NEGATIVE_INFINITY = 5
    comptime LOGICAL_NOT = 6


@always_inline
def _test[kind: Int](value: Float64) -> Bool:
    comptime if kind == _Predicate.FINITE:
        return not (_test[_Predicate.INFINITE](value) or _test[_Predicate.NAN](value))
    elif kind == _Predicate.INFINITE:
        # Bit tests also classify signaling NaNs without raising FE_INVALID.
        var magnitude = bitcast[DType.uint64](value) & 0x7fffffffffffffff
        return magnitude == 0x7ff0000000000000
    elif kind == _Predicate.NAN:
        var magnitude = bitcast[DType.uint64](value) & 0x7fffffffffffffff
        return magnitude > 0x7ff0000000000000
    elif kind == _Predicate.POSITIVE_INFINITY:
        return _test[_Predicate.INFINITE](value) and not _test[_Predicate.SIGN](value)
    elif kind == _Predicate.NEGATIVE_INFINITY:
        return _test[_Predicate.INFINITE](value) and _test[_Predicate.SIGN](value)
    elif kind == _Predicate.LOGICAL_NOT:
        return not _float_truth(value)
    else:
        return bitcast[DType.int64](value) < 0


@no_inline
def _zero_bits(bits: UInt64) -> Bool:
    # Keep the scalar test in integer registers. The optimizer can turn
    # a floating input's masked comparison into fcmp, which signals on sNaN.
    return (bits & 0x7fffffffffffffff) == 0


@always_inline
def _int_not(value: Int) -> Bool:
    return not _int_truth(value)


@always_inline
def _bool_not(value: Bool) -> Bool:
    return not value


def _negative(value: Int) -> Bool:
    return value < 0


def _map[T: ImplicitlyCopyable & Deinitable, test: def(T) thin -> Bool](
    y: Noun, scalar: T, values: List[T],
) raises -> Noun:
    if y.is_scalar():
        return Noun(test(scalar))
    var out = Noun(False)
    out.rank = VECTOR_RANK
    out.bool_values.reserve(len(values))
    for value in values:
        out.bool_values.append(test(value))
    out.set_shape(y.dims())
    return out^


def _validate_predicate_input(y: Noun) raises:
    if y.rank > VECTOR_RANK:
        var item_bytes = size_of[Bool]() if y.is_bool() else size_of[Float64]()
        _ = _numpy_shape_size["numpy predicate input"](y._dimensions, item_bytes)
    if y.is_float64():
        _validate_float64(y)
    elif y.is_int():
        _validate_int64(y)
    else:
        _validate_bool(y)


def _classify[kind: Int](y: Noun) raises -> Noun:
    _validate_predicate_input(y)
    if y.is_float64():
        comptime if kind == _Predicate.LOGICAL_NOT:
            if y.is_scalar():
                return Noun(_zero_bits(bitcast[DType.uint64](y.float_value)))
        return _map[Float64, _test[kind]](y, y.float_value, y.float_values)
    if y.is_int():
        comptime if kind == _Predicate.SIGN:
            return _map[Int, _negative](y, y.int_value, y.int_values)
    comptime if kind == _Predicate.LOGICAL_NOT:
        if y.is_int():
            return _map[Int, _int_not](y, y.int_value, y.int_values)
        return _map[Bool, _bool_not](y, y.bool_value, y.bool_values)
    # All integer and Bool values are finite. Bool has no sign bit.
    comptime value = kind == _Predicate.FINITE
    var out = Noun(value)
    if not y.is_scalar():
        out.rank = VECTOR_RANK
        out.bool_values = List[Bool](length=y.length(), fill=value)
        out.set_shape(y.dims())
    return out^


def numpy_isfinite(y: Noun) raises -> Noun:
    """Return whether each value is finite."""
    return _classify[_Predicate.FINITE](y)


def numpy_isinf(y: Noun) raises -> Noun:
    """Return whether each value is positive or negative infinity."""
    return _classify[_Predicate.INFINITE](y)


def numpy_isnan(y: Noun) raises -> Noun:
    """Return whether each value is a NaN."""
    return _classify[_Predicate.NAN](y)


def numpy_signbit(y: Noun) raises -> Noun:
    """Return the sign bit, including for signed zeros and NaNs."""
    return _classify[_Predicate.SIGN](y)


def numpy_isposinf(y: Noun) raises -> Noun:
    """Return whether each value is positive infinity."""
    return _classify[_Predicate.POSITIVE_INFINITY](y)


def numpy_isneginf(y: Noun) raises -> Noun:
    """Return whether each value is negative infinity."""
    return _classify[_Predicate.NEGATIVE_INFINITY](y)


def numpy_logical_not(y: Noun) raises -> Noun:
    """Return true for either floating zero, integer zero, or false Bool."""
    return _classify[_Predicate.LOGICAL_NOT](y)
