"""S3 experiment: complex pairs in existing Mojj Float64 storage; no public API."""

from std.collections import List
from std.math import cos, isfinite, sin

from mojj import Noun
from mojj._noun_storage import _validate_float64


# A deliberately bounded experiment, not the algorithm's mathematical limit.
comptime MAX_LENGTH = 65536
comptime PI = 3.141592653589793238462643383279502884


struct Direction(Equatable, ImplicitlyCopyable):
    var sign: Int

    def __init__(out self, sign: Int):
        self.sign = sign

    def __eq__(self, other: Self) -> Bool:
        return self.sign == other.sign

    def __ne__(self, other: Self) -> Bool:
        return not self == other

    comptime FORWARD = Self(-1)
    comptime INVERSE = Self(1)


def complex_length(pairs: Noun) raises -> Int:
    """Borrow, validate storage/shape and require finite real and imaginary lanes."""
    _validate_float64(pairs)
    if pairs.rank != 2 or pairs._dimensions[1] != 2:
        raise Error("complex trial requires shape [n, 2]")
    for value in pairs.float_values:
        if not isfinite(value):
            raise Error("complex trial requires finite components")
    return pairs._dimensions[0]


def pack(real: Noun, imag: Noun) raises -> Noun:
    """Copy two same-shaped Float64 vectors into an independently owned [n, 2]."""
    _validate_float64(real)
    _validate_float64(imag)
    if not real.is_vector() or not imag.is_vector() or not real.same_shape(imag):
        raise Error("pack requires same-shaped Float64 vectors")
    var n = real.length()
    var values = List[Float64](length=2 * n, fill=0.)
    for j in range(n):
        values[2 * j] = real.float_values[j]
        values[2 * j + 1] = imag.float_values[j]
    var result = Noun.from_owned_float64(values^)
    result.set_shape([n, 2])
    _ = complex_length(result)
    return result^


def unpack(pairs: Noun) raises -> Tuple[Noun, Noun]:
    """Copy into two independently owned Float64 vectors; no complex dtype cast."""
    var n = complex_length(pairs)
    var real = List[Float64](length=n, fill=0.)
    var imag = List[Float64](length=n, fill=0.)
    for j in range(n):
        real[j] = pairs.float_values[2 * j]
        imag[j] = pairs.float_values[2 * j + 1]
    return (Noun.from_owned_float64(real^), Noun.from_owned_float64(imag^))


def workspace_length(n: Int) raises -> Int:
    """Convolution length, or zero for the allocation-free singleton kernel."""
    if n < 1:
        raise Error("FFT trial requires a nonempty complex vector")
    if n > MAX_LENGTH:
        raise Error("FFT trial length exceeds MAX_LENGTH=65536")
    if n == 1:
        return 0
    var m = 1
    while m < 2 * n - 1:
        m *= 2
    return m


def scratch_bytes(n: Int) raises -> Int:
    # Two interleaved m-complex buffers, 2 * 2 * m * sizeof(Float64).
    return 32 * workspace_length(n)


def _radix2(mut values: List[Float64], direction: Direction):
    """In-place iterative Cooley-Tukey; caller guarantees a power-of-two length."""
    var n = len(values) // 2
    var j = 0
    for i in range(1, n):
        var bit = n >> 1
        while j & bit:
            j ^= bit
            bit >>= 1
        j ^= bit
        if i < j:
            for lane in range(2):
                var saved = values[2 * i + lane]
                values[2 * i + lane] = values[2 * j + lane]
                values[2 * j + lane] = saved
    var width = 2
    while width <= n:
        var half = width // 2
        for k in range(half):
            # Direct twiddles avoid the drift of a long multiplicative recurrence.
            var angle = Float64(direction.sign) * (2 * PI * Float64(k) / Float64(width))
            var wr = cos(angle)
            var wi = sin(angle)
            var left = k
            while left < n:
                var right = left + half
                var rr = values[2 * right]
                var ri = values[2 * right + 1]
                var tr = wr * rr - wi * ri
                var ti = wr * ri + wi * rr
                var lr = values[2 * left]
                var li = values[2 * left + 1]
                values[2 * left] = lr + tr
                values[2 * left + 1] = li + ti
                values[2 * right] = lr - tr
                values[2 * right + 1] = li - ti
                left += width
        width *= 2
    if direction == Direction.INVERSE:
        for i in range(2 * n):
            values[i] /= Float64(n)


def transform(pairs: Noun, direction: Direction) raises -> Noun:
    """Bluestein DFT for every admitted n; forward unscaled, inverse divided by n.

    The caller's Noun is borrowed. Both scratch buffers and the returned Noun are
    fresh owned storage. No plans, borrowed output, Python or external FFT calls.
    """
    if direction != Direction.FORWARD and direction != Direction.INVERSE:
        raise Error("unknown FFT direction")
    var n = complex_length(pairs)
    var m = workspace_length(n)
    if n == 1:
        return pairs.copy()
    var a = List[Float64](length=2 * m, fill=0.)
    var b = List[Float64](length=2 * m, fill=0.)
    for j in range(n):
        # n <= 65536 makes j*j safe in this toolchain's 64-bit Int. Reduce in
        # integers before conversion: large unreduced chirp angles lose accuracy.
        var residue = (j * j) % (2 * n)
        var angle = Float64(direction.sign) * PI * Float64(residue) / Float64(n)
        var cr = cos(angle)
        var ci = sin(angle)
        var xr = pairs.float_values[2 * j]
        var xi = pairs.float_values[2 * j + 1]
        a[2 * j] = xr * cr - xi * ci
        a[2 * j + 1] = xr * ci + xi * cr
        b[2 * j] = cr
        b[2 * j + 1] = -ci
        if j != 0:
            b[2 * (m - j)] = cr
            b[2 * (m - j) + 1] = -ci
    _radix2(a, Direction.FORWARD)
    _radix2(b, Direction.FORWARD)
    for j in range(m):
        var ar = a[2 * j]
        var ai = a[2 * j + 1]
        var br = b[2 * j]
        var bi = b[2 * j + 1]
        a[2 * j] = ar * br - ai * bi
        a[2 * j + 1] = ar * bi + ai * br
    _radix2(a, Direction.INVERSE)  # 1/m convolution normalization, independent of 1/n.
    var values = List[Float64](length=2 * n, fill=0.)
    var scale = 1. / Float64(n) if direction == Direction.INVERSE else 1.
    for k in range(n):
        var residue = (k * k) % (2 * n)
        var angle = Float64(direction.sign) * PI * Float64(residue) / Float64(n)
        var cr = cos(angle)
        var ci = sin(angle)
        var ar = a[2 * k]
        var ai = a[2 * k + 1]
        values[2 * k] = (ar * cr - ai * ci) * scale
        values[2 * k + 1] = (ar * ci + ai * cr) * scale
    var result = Noun.from_owned_float64(values^)
    result.set_shape([n, 2])
    return result^
