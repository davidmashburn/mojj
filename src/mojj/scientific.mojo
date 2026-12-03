"""Real scalar kernels, sampled-vector operations and representation helpers."""

from std.collections import List
from std.ffi import external_call
from std.math import expm1

from ._float64 import _rounded_intermediate
from ._pairwise_sum import _Float64Source, _pairwise_sum
from .core import ScalarOp


struct _Libm[symbol: StringLiteral](ScalarOp):
    @staticmethod
    def apply(x: Float64) -> Float64:
        return external_call[Self.symbol, Float64](x)

    @staticmethod
    def describe() -> String:
        return String(Self.symbol)


struct Expm1(ScalarOp):
    @staticmethod
    def apply(x: Float64) -> Float64:
        return expm1(x)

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


@fieldwise_init
struct _UniformSpacing(_Float64Source, ImplicitlyCopyable):
    var dx: Float64

    def at(self, index: Int) -> Float64:
        return self.dx


@fieldwise_init
struct _CoordinateSpacing[o: Origin[mut=False]](_Float64Source, ImplicitlyCopyable):
    var x: Pointer[Float64, Self.o]

    def at(self, index: Int) -> Float64:
        return self.x[unsafe_offset=index + 1] - self.x[unsafe_offset=index]


@fieldwise_init
struct _Panels[
    o: Origin[mut=False], S: _Float64Source & ImplicitlyCopyable & Deinitable
](_Float64Source):
    """Borrow adjacent samples. Callers bound indices to the validated intervals."""
    var y: Pointer[Float64, Self.o]
    var spacing: Self.S
    var inner: Int

    def at(self, index: Int) -> Float64:
        var adjacent = self.y[unsafe_offset=(index + 1) * self.inner] + self.y[unsafe_offset=index * self.inner]
        # Each panel rounds before either an ordered prefix or a pairwise sum.
        return _rounded_intermediate(self.spacing.at(index) * adjacent / 2.0)


def _total_area[S: _Float64Source](panels: S, count: Int) -> Float64:
    return 0.0 + _pairwise_sum(panels, 0, max(0, count))


def trapezoid(y: List[Float64], dx: Float64 = 1.0) -> Float64:
    """Trapezoidal integral of uniformly spaced samples."""
    return _total_area(_Panels(y.unsafe_ptr(), _UniformSpacing(dx), 1), len(y) - 1)


def _check_coordinates(y: List[Float64], x: List[Float64]) raises:
    if len(x) != len(y):
        raise Error("trapezoid needs one coordinate per sample")


def trapezoid(y: List[Float64], x: List[Float64]) raises -> Float64:
    """Integrate in coordinate order, including repeated or decreasing coordinates.

    Requires one coordinate per sample.
    """
    _check_coordinates(y, x)
    return _total_area(_Panels(y.unsafe_ptr(), _CoordinateSpacing(x.unsafe_ptr()), 1), len(y) - 1)


def _partial_areas[S: _Float64Source](
    count: Int, panels: S, initial: Optional[Float64]
) raises -> List[Float64]:
    if count == 0:
        raise Error("cumulative_trapezoid needs at least one sample")
    var result = List[Float64](capacity=count)
    if initial:
        if initial.value() != 0.0:
            raise Error("cumulative_trapezoid initial must be zero or None")
        result.append(initial.value())
    if count > 1:
        var total = panels.at(0)
        result.append(total)
        for i in range(1, count - 1):
            total += panels.at(i)
            result.append(total)
    return result^


def cumulative_trapezoid(
    y: List[Float64], dx: Float64 = 1.0, *, initial: Optional[Float64] = None
) raises -> List[Float64]:
    """Return a partial integral per interval. Pass initial=0.0 to prepend zero."""
    return _partial_areas(len(y), _Panels(y.unsafe_ptr(), _UniformSpacing(dx), 1), initial)


def cumulative_trapezoid(
    y: List[Float64], x: List[Float64], *, initial: Optional[Float64] = None
) raises -> List[Float64]:
    """Accumulate panels in supplied coordinate order, optionally prepending zero."""
    _check_coordinates(y, x)
    return _partial_areas(len(y), _Panels(y.unsafe_ptr(), _CoordinateSpacing(x.unsafe_ptr()), 1), initial)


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
