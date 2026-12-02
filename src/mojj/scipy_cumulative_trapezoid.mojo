"""One-pass cumulative trapezoidal integration along one signed Float64 array axis."""

from std.sys import size_of

from ._float64 import _rounded_intermediate, _rounded_product
from ._numpy_layout import _axis, _numpy_shape_size, _owned_array, _validate_float64
from ._pairwise_sum import _Float64Source
from .nouns import Noun
from .scientific import _CoordinateSpacing, _UniformSpacing


def _prefixes[S: _Float64Source](
    y: Noun, spacing: S, axis: Int, initial: Optional[Float64], coordinates: Optional[Int],
) raises -> Noun:
    _validate_float64(y)
    var dims = y.dims()
    _ = _numpy_shape_size["scipy_integrate_cumulative_trapezoid"](dims, size_of[Float64]())
    var selected = _axis(y.rank, axis)
    var samples = dims[selected]
    if samples == 0:
        raise Error("cumulative_trapezoid needs at least one sample along its integration axis")
    # SciPy matches the length of diff(x) against the number of intervals.
    if coordinates and max(0, coordinates.value() - 1) != samples - 1:
        raise Error("cumulative_trapezoid needs one coordinate per sample")
    var leading = 0
    var zero = Float64(0.0)
    if initial:
        zero = initial.value()
        if zero != 0.0:
            raise Error("cumulative_trapezoid initial must be zero or None")
        leading = 1

    var extent = samples - 1 + leading
    dims[selected] = extent
    var count = (y.length() // samples) * extent
    var result = List[Float64](capacity=count)
    if count:
        var stride = 1
        for i in range(selected + 1, y.rank):
            stride *= dims[i]
        var block = samples * stride
        for outer in range(y.length() // block):
            if leading:
                for _ in range(stride):
                    result.append(zero)
            for i in range(samples - 1):
                var step = spacing.at(i)
                var before = outer * block + i * stride
                for k in range(stride):
                    var adjacent = y.float_values[before + stride + k] + y.float_values[before + k]
                    # Keep the product, halving, and prefix addition separately rounded.
                    var panel = _rounded_intermediate(_rounded_product(step, adjacent) * 0.5)
                    if i != 0:
                        panel = result[len(result) - stride] + panel
                    result.append(panel)
    return _owned_array(result^, dims)


def scipy_integrate_cumulative_trapezoid(
    y: Noun, *, dx: Float64 = 1.0, axis: Int = -1, initial: Optional[Float64] = None,
) raises -> Noun:
    """Integrate adjacent samples with uniform spacing. An initial signed zero prepends one output."""
    return _prefixes(y, _UniformSpacing(dx), axis, initial, None)


def scipy_integrate_cumulative_trapezoid(
    y: Noun, x: Noun, *, axis: Int = -1, initial: Optional[Float64] = None,
) raises -> Noun:
    """Integrate in the supplied order using a single Float64 coordinate vector for every lane."""
    _validate_float64(x)
    if not x.is_vector():
        raise Error("cumulative_trapezoid requires a one-dimensional coordinate vector")
    return _prefixes(y, _CoordinateSpacing(x.float_values.unsafe_ptr()), axis, initial, x.length())
