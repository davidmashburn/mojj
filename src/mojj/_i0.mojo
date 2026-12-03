"""Unscaled modified Bessel I0 from the scaled Cephes kernel."""

from std.ffi import external_call
from std.math import isinf, isnan, nan

from ._i0e import I0e
from .core import ScalarOp


struct I0(ScalarOp):
    """Modified Bessel I0 via exp(|x|)*I0e(x), matching NumPy/SciPy overflow limits."""

    @staticmethod
    def apply(x: Float64) -> Float64:
        if isnan(x):
            return x + x  # Quiet NaNs; no payload or FP flag promise.
        if isinf(x):
            return nan[DType.float64]()
        if x == 0.0:
            return 1.0
        return external_call["exp", Float64](abs(x)) * I0e.apply(x)

    @staticmethod
    def describe() -> String:
        return "i0"
