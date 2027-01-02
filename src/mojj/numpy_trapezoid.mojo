"""Trapezoidal integration along one signed Float64 array axis."""

from std.collections import List
from std.sys import size_of

from ._numpy_layout import _axis, _numpy_shape_size, _validate_float64
from ._pairwise_sum import _Float64Source
from .nouns import Noun
from .numpy_reductions import _reduce, _Reduction
from .scientific import _CoordinateSpacing, _Panels, _total_area, _UniformSpacing


@fieldwise_init
struct _Trapezoid[S: _Float64Source & ImplicitlyCopyable & Deinitable](_Reduction):
    comptime accepts_scalar_axis = False
    var spacing: Self.S

    def scalar(self, value: Float64) -> Float64:
        # _reduce rejects a scalar's mandatory integration axis before this call.
        return 0.0

    def lane(self, values: List[Float64], start: Int, extent: Int, inner: Int) -> Float64:
        var count = max(0, extent - 1)
        if count == 0:
            return 0.0
        var panels = _Panels(values.unsafe_ptr().unsafe_offset(start), self.spacing, inner)
        if inner == 1:
            return _total_area(panels, count)
        # NumPy's C-order panel array sums non-contiguous lanes in axis order.
        var total = Float64(0.0)
        for i in range(count):
            total += panels.at(i)
        return total


def _validate_trapezoid_input(y: Noun) raises:
    _validate_float64(y)
    _ = _numpy_shape_size["numpy_trapezoid"](y.dims(), size_of[Float64]())


def numpy_trapezoid(y: Noun, axis: Int = -1) raises -> Noun:
    """Integrate with unit spacing along the selected axis."""
    return numpy_trapezoid(y, axis, dx=1.0)


def numpy_trapezoid(y: Noun, axis: Int = -1, *, dx: Float64) raises -> Noun:
    """Integrate at scalar spacing dx and remove the axis. Zero/one samples yield +0.

    Each panel rounds dx * (right + left) / 2 before summation. The result
    owns its storage. Defaults select the last axis and unit spacing.
    """
    _validate_trapezoid_input(y)
    return _reduce(_Trapezoid(_UniformSpacing(dx)), y, axis, False)


def numpy_trapezoid(y: Noun, axis: Int = -1, *, x: Noun) raises -> Noun:
    """Integrate with one owned Float64 coordinate vector shared by all lanes.

    x must have exactly the selected axis extent, including zero/one samples.
    Coordinates are used in supplied order, without sorting. Each panel rounds
    (x[i+1] - x[i]) * (y[i+1] + y[i]) / 2 before summation. No broadcasting of
    other x shapes is supported. x and dx are separate, exclusive overloads.
    """
    _validate_trapezoid_input(y)
    var selected = _axis(y.rank, axis)
    _validate_float64(x)
    _ = _numpy_shape_size["numpy_trapezoid x"](x.dims(), size_of[Float64]())
    if x.rank != 1:
        raise Error("trapezoid x must be a one-dimensional Float64 noun")
    if x.length() != y.dims()[selected]:
        raise Error("trapezoid needs one coordinate per sample along the selected axis")
    # The origin-typed pointer borrows x for this synchronous reduction. Reuse
    # its storage across lanes; neither coordinates nor panels are copied.
    return _reduce(_Trapezoid(_CoordinateSpacing(x.float_values.unsafe_ptr())), y, axis, False)


def scipy_integrate_trapezoid(y: Noun, axis: Int = -1) raises -> Noun:
    """Integrate with unit spacing along the selected axis."""
    return numpy_trapezoid(y, axis, dx=1.0)


def scipy_integrate_trapezoid(y: Noun, axis: Int = -1, *, dx: Float64) raises -> Noun:
    """The same uniform-spacing Float64 axis evaluation as numpy_trapezoid."""
    return numpy_trapezoid(y, axis, dx=dx)


def scipy_integrate_trapezoid(y: Noun, axis: Int = -1, *, x: Noun) raises -> Noun:
    """The same shared-coordinate Float64 axis evaluation as numpy_trapezoid."""
    return numpy_trapezoid(y, axis, x=x)
