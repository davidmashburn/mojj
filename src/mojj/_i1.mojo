"""Unscaled modified Bessel I1 from the scaled Cephes kernel."""

from std.ffi import external_call
from std.math import isinf, isnan, nan

from ._i1e import I1e
from .core import ScalarOp


struct I1(ScalarOp):
    """Modified Bessel I1 via exp(|x|)*I1e(x), matching SciPy overflow limits."""

    @staticmethod
    def apply(x: Float64) -> Float64:
        if isnan(x):
            return x + x  # Quiet NaNs; no payload or FP flag promise.
        if isinf(x):
            return nan[DType.float64]()
        if x == 0.0:
            return 0.0  # Both signed inputs return positive zero.
        return external_call["exp", Float64](abs(x)) * I1e.apply(x)

    @staticmethod
    def describe() -> String:
        return "i1"
