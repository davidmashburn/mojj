"""Direct real-valued NumPy convolution and cross-correlation for vectors."""

from std.collections import List
from std.math import fma

from ._accelerate import ACCELERATE_LIBRARY, load_ddot, open_ddot_library
from ._numpy_layout import _output_size, _validate_float64
from .nouns import Noun


struct NumpySignalMode(Equatable, ImplicitlyCopyable):
    """Select the overlap positions returned from a one-dimensional signal."""

    var _tag: Int

    def __init__(out self, tag: Int):
        self._tag = tag

    def __eq__(self, other: Self) -> Bool:
        return self._tag == other._tag

    def __ne__(self, other: Self) -> Bool:
        return not self == other

    comptime VALID = Self(0)
    comptime SAME = Self(1)
    comptime FULL = Self(2)


# NumPy 2.5.5 small_correlate unrolls complete kernels through this width.
comptime _SMALL_KERNEL = 11


def _direct_dot(
    signal: List[Float64], start: Int, kernel: List[Float64], j: Int, count: Int,
) -> Float64:
    var total = Float64(0.0)
    for i in range(count):
        total = fma(signal[start + i], kernel[j + i], total)
    return total


def _windows[D: def(Int, Int, Int) raises -> Float64](
    signal: List[Float64], kernel: List[Float64], first: Int, count: Int,
    reverse: Bool, dot: D,
) raises -> Noun:
    var k = len(kernel)
    var out = List[Float64](capacity=count)
    for i in range(count):
        # Cropping before reversal matters for SAME with an even kernel.
        var lag = first + (count - 1 - i if reverse else i)
        var start = max(0, lag - k + 1)
        var width = min(len(signal), lag + 1) - start
        var j = start + k - 1 - lag
        if width == k and k <= _SMALL_KERNEL:
            out.append(_direct_dot(signal, start, kernel, j, width))
        else:
            out.append(dot(start, j, width))
    return Noun.from_owned_float64(out^)


def _overlaps(
    signal: List[Float64], kernel: List[Float64], mode: NumpySignalMode,
    reverse: Bool, library_path: String,
) raises -> Noun:
    var n = len(signal)
    var k = len(kernel)
    var first = 0
    var count = n + k - 1
    if mode == NumpySignalMode.SAME:
        first = (k - 1) // 2
        count = n
    elif mode == NumpySignalMode.VALID:
        first = k - 1
        count = n - k + 1
    elif mode != NumpySignalMode.FULL:
        raise Error("unknown NumPy signal mode")
    _ = _output_size([count])

    # Partial overlaps always take NumPy's dot path. Both strides are +1
    # because convolve materializes its reversed kernel before correlation.
    if (
        k <= Int(Int32.MAX) and k > 1
        and (mode != NumpySignalMode.VALID or k > _SMALL_KERNEL)
    ):
        var handle = open_ddot_library(library_path)
        if handle:
            var provider = load_ddot(handle.value())

            def dot(start: Int, j: Int, width: Int) raises {imm} -> Float64:
                return provider.apply(signal, start, kernel, j, width)

            return _windows(signal, kernel, first, count, reverse, dot)

    def native(start: Int, j: Int, width: Int) raises {imm} -> Float64:
        return _direct_dot(signal, start, kernel, j, width)

    return _windows(signal, kernel, first, count, reverse, native)


def _ordered[convolve: Bool](
    signal: List[Float64], kernel: List[Float64], mode: NumpySignalMode,
    swapped: Bool, library_path: String,
) raises -> Noun:
    comptime if convolve:
        var reversed_kernel = List[Float64](capacity=len(kernel))
        for i in range(len(kernel)):
            reversed_kernel.append(kernel[len(kernel) - 1 - i])
        return _overlaps(signal, reversed_kernel, mode, False, library_path)
    else:
        return _overlaps(signal, kernel, mode, swapped, library_path)


def _signal[convolve: Bool](
    a: Noun, v: Noun, mode: NumpySignalMode, library_path: String = ACCELERATE_LIBRARY,
) raises -> Noun:
    _validate_float64(a)
    _validate_float64(v)
    if not (a.is_vector() and v.is_vector()):
        raise Error("NumPy signal kernels require one-dimensional vectors")
    if a.length() == 0 or v.length() == 0:
        raise Error("NumPy signal kernels require nonempty vectors")
    if a.length() < v.length():
        return _ordered[convolve](v.float_values, a.float_values, mode, True, library_path)
    return _ordered[convolve](a.float_values, v.float_values, mode, False, library_path)


def numpy_convolve(
    a: Noun, v: Noun, mode: NumpySignalMode = NumpySignalMode.FULL,
) raises -> Noun:
    """Linear convolution of two nonempty Float64 vectors."""
    return _signal[True](a, v, mode)


def numpy_correlate(
    a: Noun, v: Noun, mode: NumpySignalMode = NumpySignalMode.VALID,
) raises -> Noun:
    """Real cross-correlation of two nonempty Float64 vectors."""
    return _signal[False](a, v, mode)
