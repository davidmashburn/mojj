"""Real Float64 softmax and log-softmax over all atoms or one signed axis."""

from std.collections import List
from std.ffi import external_call
from std.math import fma, inf, isfinite, isnan, nan
from std.sys import size_of

from ._numpy_layout import _axis, _numpy_shape_size, _owned_array, _validate_float64
from .nouns import Noun
from .scientific import Log1p


def _normalize_lane[logarithmic: Bool](
    values: List[Float64], mut result: List[Float64], start: Int, extent: Int, stride: Int,
):
    var peak = -inf[DType.float64]()
    var second = peak
    var peak_index = start
    for i in range(extent):
        var index = start + i * stride
        var x = values[index]
        if isnan(x):
            peak = x
            break
        if x > peak:
            second = peak
            peak = x
            peak_index = index
        elif x > second:
            second = x

    if not isfinite(peak):
        for i in range(extent):
            var index = start + i * stride
            var value = nan[DType.float64]()
            comptime if logarithmic:
                if peak == inf[DType.float64]() and values[index] < peak:
                    value = -inf[DType.float64]()
            result[index] = value
        return

    # Keep one peak separate so log1p retains a small correction even when
    # adding the other weights to 1 would round it away.
    # Shift tiny tails before summing so separately underflowing weights can
    # still contribute a representable log-probability at the peak.
    comptime tiny_shift = 512.0
    var shift = Float64(0)
    comptime if logarithmic:
        if second - peak < -tiny_shift:
            shift = tiny_shift
    var tail = Float64(0)
    var lost = Float64(0)
    for i in range(extent):
        var index = start + i * stride
        var gap = values[index] - peak
        var weight = Float64(1)
        if index != peak_index:
            weight = external_call["exp", Float64](gap + shift)
            if weight != 0.0:
                # FastTwoSum recovers the part of x - peak lost to rounding.
                # Correct exp with its derivative before normalizing the lane.
                var x = values[index]
                var residual = ((x - gap) - peak) if abs(x) >= abs(peak) else (x - (gap + peak))
                weight = fma(weight, residual, weight)
            var corrected = weight - lost
            var updated = tail + corrected
            lost = (updated - tail) - corrected
            tail = updated
        result[index] = gap if logarithmic else weight
    comptime if logarithmic:
        if shift != 0:
            tail *= external_call["exp", Float64](-Float64(tiny_shift))
        var log_total = Log1p.apply(tail)
        for i in range(extent):
            var index = start + i * stride
            result[index] -= log_total
    else:
        var total = 1.0 + tail
        for i in range(extent):
            var index = start + i * stride
            result[index] /= total


def _normalize[logarithmic: Bool](y: Noun, axis: Optional[Int]) raises -> Noun:
    _validate_float64(y)
    if y.is_scalar():
        if axis:
            _ = _axis(1, axis.value())
        if not isfinite(y.float_value):
            return Noun(nan[DType.float64]())
        return Noun(Float64(0 if logarithmic else 1))

    var dims = y.dims()
    _ = _numpy_shape_size["scipy_special_softmax"](dims, size_of[Float64]())
    var selected = _axis(y.rank, axis.value()) if axis else 0
    var atoms = len(y.float_values)
    var extent = dims[selected] if axis else atoms
    if extent == 0:
        raise Error("softmax requires a nonempty reduction axis")
    var result = List[Float64](length=atoms, fill=0)
    if atoms:
        var stride = 1
        if axis:
            for i in range(selected + 1, y.rank):
                stride *= dims[i]
        for lane in range(atoms // extent):
            var start = (lane // stride) * extent * stride + lane % stride
            _normalize_lane[logarithmic](y.float_values, result, start, extent, stride)
    return _owned_array(result^, dims)


def scipy_special_softmax(y: Noun, axis: Optional[Int] = None) raises -> Noun:
    """Return probabilities with the input shape, normalizing all atoms or one axis.

    Lanes containing NaN or positive infinity, and all-negative-infinity lanes,
    return all NaNs. A zero-length reduction axis raises.
    """
    return _normalize[False](y, axis)


def scipy_special_log_softmax(y: Noun, axis: Optional[Int] = None) raises -> Noun:
    """Return log-probabilities with the input shape, retaining small peak corrections.

    For a lane containing positive infinity, each positive infinity becomes NaN
    and each smaller input becomes negative infinity. Any input NaN takes
    precedence. An all-negative-infinity lane gives NaNs.
    """
    return _normalize[True](y, axis)
