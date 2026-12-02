"""Composite Simpson integration of equally spaced Float64 samples."""

from std.collections import List
from std.math import isfinite, nan
from std.sys import size_of

from ._float64 import _rounded_product
from ._numpy_layout import _axis, _numpy_shape_size, _validate_float64
from ._pairwise_sum import _Float64Source, _pairwise_sum
from .nouns import Noun
from .numpy_reductions import _reduce, _Reduction


@fieldwise_init
struct _SimpsonPanels[o: Origin[mut=False]](_Float64Source):
    var values: Pointer[Float64, Self.o]
    var inner: Int

    def at(self, panel: Int) -> Float64:
        var i = 2 * panel * self.inner
        return (self.values[unsafe_offset=i] + _rounded_product(4.0, self.values[unsafe_offset=i + self.inner])
                + self.values[unsafe_offset=i + 2 * self.inner])


@fieldwise_init
struct _CompensatedSum:
    var total: Float64
    var correction: Float64

    def add(mut self, term: Float64):
        var updated = self.total + term
        self.correction += (((self.total - updated) + term) if abs(self.total) >= abs(term)
                            else ((term - updated) + self.total))
        self.total = updated

    def value(self) -> Float64:
        return self.total + self.correction


def _recover_finite_lane(
    values: List[Float64], start: Int, extent: Int, inner: Int, dx: Float64, area: Float64,
) -> Float64:
    # The ordinary rule may overflow a panel or its sum before multiplying by
    # the spacing. Scale every finite ordinate down by an exact power of two.
    # A binary64 sample multiplied by any panel weight, then accumulated across
    # even Int.MAX samples, remains representable at this scale.
    comptime headroom = Float64(2**128)
    var scaled = _CompensatedSum(0., 0.)
    var tiny = _CompensatedSum(0., 0.)
    for i in range(extent):
        var y = values[start + i * inner]
        if not isfinite(y):
            return area
        var weight: Int
        if extent == 2:
            weight = 6
        elif extent % 2 == 0 and i >= extent - 3:
            # Overlap the last ordinary panel with the last-interval correction.
            weight = 15 if i == extent - 3 else (12 if i == extent - 2 else 5)
        elif i == 0 or i == extent - 1:
            weight = 4
        else:
            weight = 16 if i % 2 != 0 else 8
        # Keep tiny terms in original units. They can determine the entire
        # integral when large terms cancel, even with a very large spacing.
        if abs(y) < 1e-265:
            tiny.add(_rounded_product(y, Float64(weight)))
        else:
            scaled.add(_rounded_product(y / headroom, Float64(weight)))
    return _rounded_product(scaled.value() * (dx / 12.0), headroom) + tiny.value() * (dx / 12.0)


@fieldwise_init
struct _Simpson(_Reduction):
    comptime accepts_scalar_axis = False
    var dx: Float64

    def scalar(self, value: Float64) -> Float64:
        # A signed integration axis is mandatory, so _reduce rejects scalars.
        return nan[DType.float64]()

    def lane(self, values: List[Float64], start: Int, extent: Int, inner: Int) -> Float64:
        var dx = self.dx
        var scale = Float64(1.0)
        if abs(dx) < 3e-307 and dx != 0.0:
            # Keep dx/3 and the tail weights normal, then round the final integral.
            dx *= Float64(2**64)
            scale = 1.0 / Float64(2**64)
        if extent == 2:
            var area = 0.0 + _rounded_product(0.5 * dx, values[start + inner] + values[start])
            if not isfinite(area) and isfinite(dx):
                area = _recover_finite_lane(values, start, extent, inner, dx, area)
            return scale * area
        var panels = _SimpsonPanels(values.unsafe_ptr().unsafe_offset(start), inner)
        var count = (extent - 1) // 2
        var total = Float64(0.0)
        if inner == 1:
            total += _pairwise_sum(panels, 0, count)
        else:
            for i in range(count):
                total += panels.at(i)
        var area = _rounded_product(dx / 3.0, total)
        if extent % 2 == 0:
            if not isfinite(dx):
                return nan[DType.float64]()
            # Uniform Cartwright correction. Computing h² or h³ here can
            # overflow or underflow even for a modest, representable integral.
            var last = start + (extent - 1) * inner
            var a = _rounded_product((5.0 / 12.0) * dx, values[last])
            var b = _rounded_product((2.0 / 3.0) * dx, values[last - inner])
            var c = _rounded_product(dx / 12.0, values[last - 2 * inner])
            area = 0.0 + (area + ((a + b) - c))
        if not isfinite(area) and isfinite(dx):
            area = _recover_finite_lane(values, start, extent, inner, dx, area)
        return scale * area


def scipy_integrate_simpson(y: Noun, *, dx: Float64 = 1.0, axis: Int = -1) raises -> Noun:
    """Integrate one nonempty signed axis, omitting it from the result."""
    if y.rank > 1 or y.length() == 0:
        _validate_float64(y)
        if y.rank > 1:
            _ = _numpy_shape_size["scipy_integrate_simpson"](y._dimensions, size_of[Float64]())
        if y.axis_length(_axis(y.rank, axis)) == 0:
            raise Error("scipy_integrate_simpson needs at least one sample on its integration axis")
    return _reduce(_Simpson(dx), y, axis, False)
