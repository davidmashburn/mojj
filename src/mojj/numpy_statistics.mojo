"""Two-pass variance and standard deviation for owned Float64 nouns."""

from std.collections import List
from std.math import sqrt

from ._float64 import _rounded_product
from ._pairwise_sum import _Float64Source, _ListSource
from .nouns import Noun
from .numpy_reductions import _reduce, _Reduction, _source_axis_sum


@fieldwise_init
struct _SquaredDeviations[origin: Origin[mut=False]](_Float64Source):
    var values: _ListSource[Self.origin]
    var mean: Float64

    def at(self, index: Int) -> Float64:
        var deviation = self.values.at(index) - self.mean
        return _rounded_product(deviation, deviation)


@fieldwise_init
struct _Variance[root: Bool](_Reduction):
    comptime accepts_scalar_axis = False
    var ddof: Int

    def _finish(self, squared_sum: Float64, extent: Int) -> Float64:
        # NumPy computes max(rcount - ddof, 0) in signed machine integers.
        # An overflowing positive difference wraps negative before the clamp.
        var divisor = 0
        if self.ddof < extent and self.ddof >= extent - Int.MAX:
            divisor = extent - self.ddof
        var variance = squared_sum / Float64(divisor)
        comptime if Self.root:
            return sqrt(variance)
        else:
            return variance

    def scalar(self, value: Float64) -> Float64:
        var deviation = value - value
        return self._finish(_rounded_product(deviation, deviation), 1)

    def lane(self, values: List[Float64], start: Int, extent: Int, inner: Int) -> Float64:
        var source = _ListSource(values)
        var mean = _source_axis_sum(source, start, extent, inner) / Float64(extent)
        var deviations = _SquaredDeviations(source^, mean)
        return self._finish(_source_axis_sum(deviations, start, extent, inner), extent)


def numpy_var(
    y: Noun, axis: Optional[Int] = None, *, ddof: Int = 0, keepdims: Bool = False,
) raises -> Noun:
    """Variance over all atoms or one signed axis using an integer ddof."""
    return _reduce(_Variance[False](ddof), y, axis, keepdims)


def numpy_std(
    y: Noun, axis: Optional[Int] = None, *, ddof: Int = 0, keepdims: Bool = False,
) raises -> Noun:
    """Square root of numpy_var with the same axis and degrees of freedom."""
    return _reduce(_Variance[True](ddof), y, axis, keepdims)
