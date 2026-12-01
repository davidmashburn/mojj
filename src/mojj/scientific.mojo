"""Real scalar kernels, sampled-vector operations and representation helpers."""

from std.collections import List
from std.ffi import external_call

from .core import ScalarOp


struct Expm1(ScalarOp):
    @staticmethod
    def apply(x: Float64) -> Float64:
        return external_call["expm1", Float64](x)

    @staticmethod
    def describe() -> String:
        return "expm1"


struct Log1p(ScalarOp):
    @staticmethod
    def apply(x: Float64) -> Float64:
        return external_call["log1p", Float64](x)

    @staticmethod
    def describe() -> String:
        return "log1p"


struct Expit(ScalarOp):
    @staticmethod
    def apply(x: Float64) -> Float64:
        if x >= 0:
            return 1.0 / (1.0 + external_call["exp", Float64](-x))
        var t = external_call["exp", Float64](x)
        return t / (1.0 + t)

    @staticmethod
    def describe() -> String:
        return "expit"


def diff(y: List[Float64]) -> List[Float64]:
    """First differences of consecutive vector elements."""
    var count = max(0, len(y) - 1)
    var result = List[Float64](length=count, fill=0.0)
    for i in range(count):
        result[i] = y[i + 1] - y[i]
    return result^


def _panel(left: Float64, right: Float64, dx: Float64) -> Float64:
    return dx * (left + right) / 2.0


def trapezoid(y: List[Float64], dx: Float64 = 1.0) -> Float64:
    """Trapezoidal integral of uniformly spaced samples."""
    var total: Float64 = 0.0
    for i in range(1, len(y)):
        total += _panel(y[i - 1], y[i], dx)
    return total


def cumulative_trapezoid(y: List[Float64], dx: Float64 = 1.0) raises -> List[Float64]:
    """One partial integral per interval, matching SciPy's initial=None."""
    if len(y) == 0:
        raise Error("cumulative_trapezoid needs at least one sample")
    var result = List[Float64]()
    var total: Float64 = 0.0
    for i in range(1, len(y)):
        total += _panel(y[i - 1], y[i], dx)
        result.append(total)
    return result^


def packbits(bits: List[Int]) -> List[UInt8]:
    """Pack nonzero values MSB first with zero padding in the final byte."""
    var result = List[UInt8]()
    var byte: UInt8 = 0
    for i in range(len(bits)):
        if bits[i] != 0:
            byte |= UInt8(1) << UInt8(7 - i % 8)
        if i % 8 == 7 or i == len(bits) - 1:
            result.append(byte)
            byte = 0
    return result^


def unpackbits(data: List[UInt8]) -> List[UInt8]:
    """Expand every byte into eight MSB-first uint8 values."""
    var result = List[UInt8]()
    for byte in data:
        for shift in range(7, -1, -1):
            result.append((byte >> UInt8(shift)) & 1)
    return result^


def binary_repr(value: Int) -> String:
    """Unpadded signed binary text (NumPy's width=None)."""
    var magnitude = abs(Int128(value))
    var result = String()
    if value < 0:
        result += "-"
    var mask: Int128 = 1
    while mask <= magnitude // 2:
        mask <<= 1
    while mask > 0:
        result += "1" if magnitude & mask else "0"
        mask >>= 1
    return result^
