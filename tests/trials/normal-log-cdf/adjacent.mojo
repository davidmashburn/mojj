"""Check both signs of adjacent pairs throughout the central and tail intervals."""

from std.memory import bitcast
from probe import log_cdf


def main() raises:
    var state = UInt64(317023)
    for i in range(4_000_000):
        state = state * UInt64(6364136223846793005) + UInt64(1442695040888963407)
        var a = Float64(state >> 11) * 1.1102230246251565e-16
        a *= 8. if i % 2 == 0 else 39.
        var word = bitcast[DType.uint64](a)
        var b = bitcast[DType.float64](word + 1)
        if (
            log_cdf[False](a) > log_cdf[False](b)
            or log_cdf[False](-b) > log_cdf[False](-a)
        ):
            raise Error("inversion at magnitude word " + String(word))
    print("8000000 adjacent pairs, unclipped")
