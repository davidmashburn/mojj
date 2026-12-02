"""Unweighted real Float64 log-sum-exp over all atoms or one signed axis."""

from std.collections import List
from std.ffi import external_call
from std.math import expm1, inf, isfinite, isnan, nan

from .nouns import Noun
from .numpy_reductions import _reduce, _Reduction
from .scientific import Log1p


@fieldwise_init
struct _LogSumExp(_Reduction):
    comptime accepts_scalar_axis = True

    def scalar(self, value: Float64) -> Float64:
        return 0.0 + value

    def lane(self, values: List[Float64], start: Int, extent: Int, inner: Int) -> Float64:
        var peak = -inf[DType.float64]()
        var second = peak
        var peak_index = start
        for i in range(extent):
            var index = start + i * inner
            var value = values[index]
            if isnan(value):
                return nan[DType.float64]()
            if value > peak:
                second = peak
                peak = value
                peak_index = index
            elif value > second:
                second = value
        if not isfinite(peak) or not isfinite(second):
            # Empty or all -inf, a +inf, or just one finite term.
            return self.scalar(peak)

        # Near zero, shifting the other terms by peak can lose more precision
        # in the subtraction than it gains in exp. Evaluate around zero there:
        # sum(exp(x)) - 1 = expm1(peak) + sum(exp(others)).
        var near_zero = abs(peak) <= 0.5
        var origin = Float64(0.0) if near_zero else peak
        # Shift tiny tails up before accumulating them. Adding 512 is exact
        # for gaps between -1024 and -512, including the subnormal boundary.
        comptime tiny_shift = 512.0
        var shift = Float64(tiny_shift if second - origin < -tiny_shift else 0.0)
        var tail = Float64(0.0)
        var lost = Float64(0.0)
        for i in range(extent):
            var index = start + i * inner
            if index != peak_index:
                var delta = values[index] - origin
                var term = external_call["exp", Float64](delta + shift)
                var adjusted = term - lost
                var updated = tail + adjusted
                lost = (updated - tail) - adjusted
                tail = updated
        if shift != 0.0:
            tail *= external_call["exp", Float64](-Float64(tiny_shift))
        if near_zero and tail != 0.0:
            return Log1p.apply(expm1(peak) + tail)
        return peak + Log1p.apply(tail)


def scipy_special_logsumexp(y: Noun, axis: Optional[Int] = None) raises -> Noun:
    """Log of the sum of exponentials. Remove the selected axis or reduce all atoms.

    Any empty lane returns negative infinity, including an all-elements reduction
    of a multidimensional empty array. SciPy 1.18.0 raises on that latter case.
    Scalar inputs accept axes 0 and -1.
    """
    return _reduce(_LogSumExp(), y, axis, False)
