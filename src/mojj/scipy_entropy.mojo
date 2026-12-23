"""Real binary64 entropy and logarithmic products on broadcastable nouns."""

from std.collections import List
from std.ffi import external_call
from std.math import inf, isfinite, isnan, nan
from std.sys import size_of

from ._numpy_layout import _numpy_shape_size, _owned_array, _validate_float64
from ._unary_word import _UnaryWord
from .core import ScalarOp
from .nouns import Noun
from .numpy_arrays import _broadcast_arrays
from .scientific import Log1p


struct Entr(ScalarOp):
    @staticmethod
    def apply(x: Float64) -> Float64:
        if x > 0.0:
            return -x * external_call["log", Float64](x)
        if x == 0.0:
            return 0.0
        if isnan(x):
            return x
        return -inf[DType.float64]()

    @staticmethod
    def describe() -> String:
        return "entr"


comptime _WordEntr = _UnaryWord["scipy_special_entr", Entr]


def _rel_entr(x: Float64, y: Float64) raises -> Float64:
    if isnan(x) or isnan(y):
        return nan[DType.float64]()
    if x == 0.0 and y >= 0.0:
        return 0.0
    if x <= 0.0 or y <= 0.0:
        return inf[DType.float64]()

    var ratio = x / y
    if 0.5 < ratio and ratio < 2.0:
        # The subtraction is exact in this range. Forming log(x / y)
        # directly can lose most of the result when the operands are close.
        return x * Log1p.apply((x - y) / y)
    if ratio >= 2.2250738585072014e-308 and isfinite(ratio):
        return x * external_call["log", Float64](ratio)
    # Division may overflow or round to a subnormal with few significant bits.
    return x * (external_call["log", Float64](x) - external_call["log", Float64](y))


def _xlog[one_plus: Bool](x: Float64, y: Float64) raises -> Float64:
    if x == 0.0 and not isnan(y):
        return 0.0
    comptime if one_plus:
        return x * Log1p.apply(y)
    else:
        return x * external_call["log", Float64](y)


def _binary[op: def(Float64, Float64) raises thin -> Float64](x: Noun, y: Noun) raises -> Noun:
    _validate_float64(x)
    _validate_float64(y)
    if x.is_scalar() and y.is_scalar():
        return Noun(op(x.float_value, y.float_value))
    if x.rank > 1:
        _ = _numpy_shape_size["scipy special"](x._dimensions, size_of[Float64]())
    if y.rank > 1:
        _ = _numpy_shape_size["scipy special"](y._dimensions, size_of[Float64]())
    var dims = List[Int]()
    var values = _broadcast_arrays[Float64, Float64, Float64, op](
        x, y, x.float_value, y.float_value, x.float_values, y.float_values, 0.0, dims,
    )
    # Two representable empty inputs may broadcast to an impossible byte extent.
    if len(values) == 0:
        _ = _numpy_shape_size["scipy special"](dims, size_of[Float64]())
    return _owned_array(values^, dims)


def scipy_special_entr(y: Noun) raises -> Noun:
    """Elementwise -x*log(x) on positive inputs, with entr's extended-real domain."""
    if y.rank > 1:
        _ = _numpy_shape_size["scipy_special_entr"](y._dimensions, size_of[Float64]())
    return _WordEntr.monad(y)


def scipy_special_rel_entr(x: Noun, y: Noun) raises -> Noun:
    """Elementwise relative entropy x*log(x/y) for two broadcastable nouns."""
    return _binary[_rel_entr](x, y)


def scipy_special_xlogy(x: Noun, y: Noun) raises -> Noun:
    """Elementwise x*log(y), with +0 for a zero x and a non-NaN y."""
    return _binary[_xlog[False]](x, y)


def scipy_special_xlog1py(x: Noun, y: Noun) raises -> Noun:
    """Elementwise x*log1p(y), with +0 for a zero x and a non-NaN y."""
    return _binary[_xlog[True]](x, y)
