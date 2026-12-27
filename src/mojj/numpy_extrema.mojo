"""Minimum and maximum of owned Float64 nouns over all atoms or one axis."""

from std.collections import List
from std.math import inf, isnan
from std.memory import bitcast
from std.sys import llvm_intrinsic

from ._numpy_layout import _axis, _validate_float64
from .nouns import Noun
from .numpy_reductions import _reduce, _Reduction


def _quiet_nan(value: Float64) -> Float64:
    return bitcast[DType.float64](bitcast[DType.uint64](value) | (UInt64(1) << 51))


@fieldwise_init
struct _Extremum[minimum: Bool, skip_nan: Bool = False](_Reduction):
    comptime accepts_scalar_axis = True

    def scalar(self, value: Float64) -> Float64:
        return value

    def lane(self, values: List[Float64], start: Int, extent: Int, inner: Int) -> Float64:
        if extent == 1:
            return values[start]
        var result = inf[DType.float64]() if Self.minimum else -inf[DType.float64]()
        var saw_value = False
        var first_nan: Optional[Float64] = None
        for i in range(extent):
            var value = values[start + i * inner]
            if isnan(value):
                comptime if Self.skip_nan:
                    if not first_nan:
                        first_nan = value
                    continue
                else:
                    # Select the first logical NaN and quiet signaling inputs.
                    return _quiet_nan(value)
            comptime if Self.skip_nan:
                saw_value = True
            comptime if Self.minimum:
                result = llvm_intrinsic["llvm.minimum", Float64](result, value)
            else:
                result = llvm_intrinsic["llvm.maximum", Float64](result, value)
        comptime if Self.skip_nan:
            if not saw_value:
                return _quiet_nan(first_nan.value())
        return result


def _reduce_without_identity[Op: _Reduction](
    op: Op, y: Noun, axis: Optional[Int], keepdims: Bool,
) raises -> Noun:
    if y.length() == 0:
        # Validate before inspecting shape. NumPy rejects a zero selected extent
        # even when another zero extent would leave no output lanes to evaluate.
        _validate_float64(y)
        if not axis or y.axis_length(_axis(y.rank, axis.value())) == 0:
            raise Error("zero-size array to reduction operation which has no identity")
    return _reduce(op, y, axis, keepdims)


def numpy_min(y: Noun, axis: Optional[Int] = None, *, keepdims: Bool = False) raises -> Noun:
    """Minimum with NaN propagation. Mixed zero extrema resolve to negative zero."""
    return _reduce_without_identity(_Extremum[True](), y, axis, keepdims)


def numpy_nanmin(y: Noun, axis: Optional[Int] = None, *, keepdims: Bool = False) raises -> Noun:
    """Minimum skipping NaNs when a non-NaN value is present."""
    return _reduce_without_identity(_Extremum[True, skip_nan=True](), y, axis, keepdims)


def numpy_nanmax(y: Noun, axis: Optional[Int] = None, *, keepdims: Bool = False) raises -> Noun:
    """Maximum skipping NaNs when a non-NaN value is present."""
    return _reduce_without_identity(_Extremum[False, skip_nan=True](), y, axis, keepdims)


def numpy_max(y: Noun, axis: Optional[Int] = None, *, keepdims: Bool = False) raises -> Noun:
    """Maximum with NaN propagation. Mixed zero extrema resolve to positive zero."""
    return _reduce_without_identity(_Extremum[False](), y, axis, keepdims)


@fieldwise_init
struct _Ptp(_Reduction):
    comptime accepts_scalar_axis = True

    def scalar(self, value: Float64) -> Float64:
        return _quiet_nan(value) if isnan(value) else value - value

    def lane(self, values: List[Float64], start: Int, extent: Int, inner: Int) -> Float64:
        var maximum = -inf[DType.float64]()
        var minimum = inf[DType.float64]()
        for i in range(extent):
            var value = values[start + i * inner]
            if isnan(value):
                # Both extrema propagate this same first NaN.
                return _quiet_nan(value)
            maximum = llvm_intrinsic["llvm.maximum", Float64](maximum, value)
            minimum = llvm_intrinsic["llvm.minimum", Float64](minimum, value)
        return maximum - minimum


def numpy_ptp(y: Noun, axis: Optional[Int] = None, *, keepdims: Bool = False) raises -> Noun:
    """Peak-to-peak range (maximum minus minimum) with NaN propagation."""
    return _reduce_without_identity(_Ptp(), y, axis, keepdims)
