"""Unit-spacing trapezoidal integration along one signed Float64 array axis."""

from std.collections import List
from std.sys import size_of

from ._numpy_layout import _numpy_shape_size, _validate_float64
from .nouns import Noun
from .numpy_reductions import _reduce, _Reduction
from .scientific import _Panels, _total_area, _UniformSpacing


@fieldwise_init
struct _Trapezoid(_Reduction):
    comptime accepts_scalar_axis = False

    def scalar(self, value: Float64) -> Float64:
        # _reduce rejects a scalar's mandatory integration axis before this call.
        return 0.0

    def lane(self, values: List[Float64], start: Int, extent: Int, inner: Int) -> Float64:
        var count = max(0, extent - 1)
        if count == 0:
            return 0.0
        var panels = _Panels(values.unsafe_ptr().unsafe_offset(start), _UniformSpacing(1.0), inner)
        if inner == 1:
            return _total_area(panels, count)
        # NumPy's C-order panel array sums non-contiguous lanes in axis order.
        var total = Float64(0.0)
        for i in range(count):
            total += panels.at(i)
        return total


def numpy_trapezoid(y: Noun, axis: Int = -1) raises -> Noun:
    """Integrate at spacing 1 and remove the selected axis. Zero/one samples yield +0."""
    _validate_float64(y)
    _ = _numpy_shape_size["numpy_trapezoid"](y.dims(), size_of[Float64]())
    return _reduce(_Trapezoid(), y, axis, False)


def scipy_integrate_trapezoid(y: Noun, axis: Int = -1) raises -> Noun:
    """The same unit-spacing Float64 axis evaluation as numpy_trapezoid."""
    return numpy_trapezoid(y, axis)
