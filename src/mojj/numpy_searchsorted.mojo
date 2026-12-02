"""Binary insertion search in sorted, owned one-dimensional NumPy nouns."""

from std.collections import List
from std.math import isnan

from ._numpy_layout import _validate_float64, _validate_int64
from .nouns import Noun, VECTOR_RANK


struct NumpySearchSide(Equatable, ImplicitlyCopyable):
    """Which end of a run of equal values receives a new key."""

    var _tag: Int

    def __init__(out self, tag: Int):
        self._tag = tag

    def __eq__(self, other: Self) -> Bool:
        return self._tag == other._tag

    def __ne__(self, other: Self) -> Bool:
        return not self == other

    comptime LEFT = Self(0)
    comptime RIGHT = Self(1)


@always_inline
def _float_less(a: Float64, b: Float64) -> Bool:
    return a < b or (not isnan(a) and isnan(b))


@always_inline
def _int_less(a: Int, b: Int) -> Bool:
    return a < b


def _bound[T: ImplicitlyCopyable & Deinitable, less: def(T, T) thin -> Bool](
    sorted: List[T], key: T, side: NumpySearchSide,
) -> Int:
    var lo = 0
    var hi = len(sorted)
    while lo < hi:
        var mid = lo + (hi - lo) // 2
        var advance = less(sorted[mid], key) if side == NumpySearchSide.LEFT else not less(key, sorted[mid])
        if advance:
            lo = mid + 1
        else:
            hi = mid
    return lo


def _search[T: ImplicitlyCopyable & Deinitable, less: def(T, T) thin -> Bool](
    sorted: List[T], v: Noun, scalar: T, keys: List[T], side: NumpySearchSide,
) raises -> Noun:
    if v.is_scalar():
        return Noun(_bound[T, less](sorted, scalar, side))
    var result = Noun(0)
    result.rank = VECTOR_RANK
    result.int_values.reserve(len(keys))
    for key in keys:
        result.int_values.append(_bound[T, less](sorted, key, side))
    result.set_shape(v.dims())
    return result^


def numpy_searchsorted(a: Noun, v: Noun, side: NumpySearchSide = NumpySearchSide.LEFT) raises -> Noun:
    """Return Int64 insertion indices with the shape of v.

    The caller supplies a sorted ascending Float64 or Int64 vector and keys of
    the same dtype. Float64 signed zeros compare equal and all NaNs sort last.
    LEFT inserts before equal values and RIGHT after them.
    """
    if not a.is_vector():
        raise Error("numpy_searchsorted requires a one-dimensional search array")
    if side != NumpySearchSide.LEFT and side != NumpySearchSide.RIGHT:
        raise Error("unknown NumPy search side")
    if a.is_int() and v.is_int():
        _validate_int64(a)
        _validate_int64(v)
        return _search[Int, _int_less](a.int_values, v, v.int_value, v.int_values, side)
    if not a.is_float64() or not v.is_float64():
        raise Error("numpy_searchsorted requires matching Float64 or Int64 nouns")
    _validate_float64(a)
    _validate_float64(v)
    return _search[Float64, _float_less](a.float_values, v, v.float_value, v.float_values, side)
