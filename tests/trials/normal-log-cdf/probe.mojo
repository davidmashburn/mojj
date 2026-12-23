"""Compare unclipped and SciPy 1.18 tail policies for the normal log CDF."""

from std.ffi import external_call
from std.math import fma, inf, isnan
from std.memory import bitcast

from mojj.scipy_special import _INV_SQRT_TWO, _MAX_ERFC_ARGUMENT
from central import scaled_tail


def log_cdf[scipy_tails: Bool](x: Float64) -> Float64:
    if isnan(x):
        return x + x
    var a = abs(x)
    var power = (-0.5 * a) * a
    if a < 8.:
        var error = fma(-0.5 * a, a, -power)
        var p = scaled_tail(a) * external_call["exp", Float64](power)
        p *= external_call["exp", Float64](error)
        if x <= 0.:
            return external_call["log", Float64](p)
        return external_call["log1p", Float64](-p)

    comptime if scipy_tails:
        var z = a * _INV_SQRT_TWO
        if x > 0. and z > _MAX_ERFC_ARGUMENT:
            return -0.
        if x < 0. and z * z == inf[DType.float64]():
            return -inf[DType.float64]()
    if x >= 39.:
        return -0.

    # Laplace's continued fraction for the Gaussian Mills ratio.
    var c = 0.
    for k in range(26, 0, -1):
        c = Float64(k) / (a + c)
    if x < 0.:
        comptime LOG_SQRT_TWO_PI: Float64 = 0.9189385332046727
        return power - (external_call["log", Float64](a + c) + LOG_SQRT_TWO_PI)

    # Shift the exponent only where the addition is exact. Delay the
    # subnormal rounding until the final multiplication.
    comptime INV_SQRT_TWO_PI: Float64 = 0.3989422804014327
    var shift = 512. if power < -512. else 0.
    var residual = fma(-0.5 * a, a, -power)
    var scaled = external_call["exp", Float64](power + shift) / (a + c)
    scaled *= external_call["exp", Float64](residual)
    var tail = scaled * (external_call["exp", Float64](-shift) * INV_SQRT_TWO_PI)
    return external_call["log1p", Float64](-tail)


def main() raises:
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    for pattern in source.split():
        var x = bitcast[DType.float64](Int64(Int(pattern)))
        print(
            bitcast[DType.uint64](log_cdf[False](x)),
            bitcast[DType.uint64](log_cdf[True](x)),
        )
