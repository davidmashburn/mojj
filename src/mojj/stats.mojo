"""Checked Float64 statistics. Rows are variables and columns are observations."""

from std.collections import List
from std.math import isfinite, sqrt

from ._noun_storage import _validate_float64
from .nouns import Noun
from .numpy_sort import numpy_sort


def _finite(value: Float64) raises -> Float64:
    if not isfinite(value):
        raise Error("statistics require finite inputs and intermediates")
    return value


def _check_row(values: List[Float64]) raises:
    if not len(values):
        raise Error("statistics require at least one observation")
    for value in values:
        _ = _finite(value)


def _check_pair(x: List[Float64], y: List[Float64]) raises:
    if len(x) != len(y):
        raise Error("paired rows must have equal lengths")
    _check_row(x)
    _check_row(y)


def quantile(values: List[Float64], p: Float64) raises -> Float64:
    """Exact type 7 sample quantile, linearly interpolated at (n - 1) p."""
    _check_row(values)
    if not (0.0 <= p <= 1.0):
        raise Error("quantile probability must be in [0, 1]")
    var ordered = numpy_sort(Noun(values))
    var position = Float64(len(values) - 1) * p
    var lower = Int(position)
    var fraction = position - Float64(lower)
    var a = ordered.float_values[lower]
    if fraction == 0.0:
        return a
    var b = ordered.float_values[lower + 1]
    # Avoid overflowing b - a for opposite signs.
    if a < 0.0 and b > 0.0:
        return _finite((1.0 - fraction) * a + fraction * b)
    return _finite(a + fraction * (b - a))


def _two_sum(high: Float64, increment: Float64) raises -> Tuple[Float64, Float64]:
    # As in PopulationMoments, retain the rounding remainder with TwoSum.
    var updated = _finite(high + increment)
    var applied = updated - high
    return updated, _finite((high - (updated - applied)) + (increment - applied))


@fieldwise_init
struct LineFit(ImplicitlyCopyable):
    """Fit with a free intercept. Predict around the means to reduce cancellation."""

    var slope: Float64
    var intercept: Float64
    var _mean_x: Float64
    var _mean_y: Float64
    var _low_x: Float64
    var _low_y: Float64

    def predict(self, x: Float64) raises -> Float64:
        var dx = (x - self._mean_x) - self._low_x
        return _finite(self._mean_y + (self._low_y + self.slope * dx))

    def residual(self, x: Float64, y: Float64) raises -> Float64:
        var dx = (x - self._mean_x) - self._low_x
        var dy = (y - self._mean_y) - self._low_y
        return _finite(dy - self.slope * dx)


struct PairedMoments(ImplicitlyCopyable):
    """Merge disjoint chunks. A failure leaves the receiving state unchanged."""

    var count: Int
    var mean_x: Float64
    var mean_y: Float64
    var m2_x: Float64
    var m2_y: Float64
    var c_xy: Float64
    var _low_x: Float64
    var _low_y: Float64

    def __init__(out self):
        self.count = 0
        self.mean_x = 0.0
        self.mean_y = 0.0
        self.m2_x = 0.0
        self.m2_y = 0.0
        self.c_xy = 0.0
        self._low_x = 0.0
        self._low_y = 0.0

    def add(mut self, x: Float64, y: Float64) raises:
        var point = Self()
        point.count = 1
        point.mean_x = _finite(x)
        point.mean_y = _finite(y)
        self.merge(point)

    def merge(mut self, other: Self) raises:
        if other.count == 0:
            return
        if self.count == 0:
            self = other
            return
        if self.count > Int.MAX - other.count:
            raise Error("paired observation count overflow")
        var n = self.count + other.count
        var dx = (other.mean_x - self.mean_x) + (other._low_x - self._low_x)
        var dy = (other.mean_y - self.mean_y) + (other._low_y - self._low_y)
        var fraction = Float64(other.count) / Float64(n)
        var weight = Float64(self.count) * fraction
        var mx = _two_sum(self.mean_x, self._low_x + dx * fraction)
        var my = _two_sum(self.mean_y, self._low_y + dy * fraction)
        var xx = _finite(self.m2_x + other.m2_x + dx * (dx * weight))
        var yy = _finite(self.m2_y + other.m2_y + dy * (dy * weight))
        var xy = _finite(self.c_xy + other.c_xy + dx * (dy * weight))
        self.count = n
        self.mean_x = mx[0]
        self._low_x = mx[1]
        self.mean_y = my[0]
        self._low_y = my[1]
        self.m2_x = xx
        self.m2_y = yy
        self.c_xy = xy

    def population_covariance(self) raises -> Float64:
        if self.count == 0:
            raise Error("population covariance requires at least one observation")
        return _finite(self.c_xy / Float64(self.count))

    def sample_covariance(self) raises -> Float64:
        if self.count < 2:
            raise Error("sample covariance requires at least two observations")
        return _finite(self.c_xy / Float64(self.count - 1))

    def correlation(self) raises -> Float64:
        if self.m2_x <= 0.0 or self.m2_y <= 0.0:
            raise Error("correlation requires two varying rows")
        return _finite(self.c_xy / sqrt(self.m2_x) / sqrt(self.m2_y))

    def fit(self) raises -> LineFit:
        if self.count < 2:
            raise Error("line fitting requires at least two observations")
        if self.m2_x <= 0.0:
            raise Error("line fitting requires varying x")
        var slope = _finite(self.c_xy / self.m2_x)
        var offset = _finite(
            (self.mean_y - slope * self.mean_x) + (self._low_y - slope * self._low_x)
        )
        return LineFit(slope, offset, self.mean_x, self.mean_y, self._low_x, self._low_y)


def paired_moments(x: List[Float64], y: List[Float64]) raises -> PairedMoments:
    """Accumulate two finite, equally long, nonempty rows in observation order."""
    if len(x) != len(y):
        raise Error("paired rows must have equal lengths")
    if not len(x):
        raise Error("paired moments require at least one observation")
    var result = PairedMoments()
    for i in range(len(x)):
        result.add(x[i], y[i])
    return result


def _matrix_moments(sample: Noun, start: Int, width: Int) raises -> PairedMoments:
    var result = PairedMoments()
    for i in range(start, start + width):
        result.add(sample.float_values[i], sample.float_values[i + width])
    return result


def paired_moments(sample: Noun) raises -> PairedMoments:
    """Check and summarize one Float64 matrix of shape (2, observations)."""
    _validate_float64(sample)
    if sample.rank != 2 or sample.axis_length(0) != 2 or not sample.axis_length(1):
        raise Error("expected a nonempty (2, observations) matrix")
    return _matrix_moments(sample, 0, sample.axis_length(1))


def paired_batch(samples: Noun) raises -> List[PairedMoments]:
    """One independent summary per leading cell of a (batch, 2, observations) noun."""
    _validate_float64(samples)
    if (
        samples.rank != 3 or not samples.axis_length(0)
        or samples.axis_length(1) != 2 or not samples.axis_length(2)
    ):
        raise Error("expected a nonempty (batch, 2, observations) array")
    var width = samples.axis_length(2)
    var result = List[PairedMoments](capacity=samples.axis_length(0))
    for i in range(samples.axis_length(0)):
        result.append(_matrix_moments(samples, i * 2 * width, width))
    return result^


def through_origin(x: List[Float64], y: List[Float64]) raises -> Float64:
    """Least-squares slope with intercept fixed to zero."""
    _check_pair(x, y)
    if len(x) < 2:
        raise Error("through-origin fit requires at least two observations")
    var xx: Float64 = 0.0
    var xy: Float64 = 0.0
    var correction: Float64 = 0.0
    for i in range(len(x)):
        xx = _finite(xx + x[i] * x[i])
        # Sum the TwoSum remainders separately so cancelling products
        # do not erase a smaller intervening observation.
        var total = _two_sum(xy, _finite(x[i] * y[i]))
        xy = total[0]
        correction = _finite(correction + total[1])
    if xx == 0.0:
        raise Error("through-origin fit requires nonzero x energy")
    return _finite(_finite(xy + correction) / xx)


comptime IndexMatrix = List[List[Int]]
comptime Statistic = def(List[Float64], List[Float64]) raises thin -> Float64


def _gather(
    values: List[Float64], indices: List[Int], offsets: List[Int]
) raises -> List[Float64]:
    var gathered = List[Float64]()
    var extent = len(offsets) - 1 if len(offsets) else len(values)
    for index in indices:
        if index < 0 or index >= extent:
            raise Error("resampling index out of range")
        if len(offsets):
            for i in range(offsets[index], offsets[index + 1]):
                gathered.append(values[i])
        else:
            gathered.append(values[index])
    return gathered^


def _map_draws[statistic: Statistic](
    x: List[Float64], y: List[Float64], x_draws: IndexMatrix, y_draws: IndexMatrix,
    offsets: List[Int],
) raises -> List[Float64]:
    if not len(x_draws) or len(x_draws) != len(y_draws):
        raise Error("require equal, positive replicate counts")
    if not len(x_draws[0]) or not len(y_draws[0]):
        raise Error("a replicate must select at least one item per row")
    var estimates = List[Float64](capacity=len(x_draws))
    for i in range(len(x_draws)):
        try:
            if len(x_draws[i]) != len(x_draws[0]) or len(y_draws[i]) != len(y_draws[0]):
                raise Error("index matrices must be rectangular")
            var xs = _gather(x, x_draws[i], offsets)
            var ys = _gather(y, y_draws[i], offsets)
            estimates.append(_finite(statistic(xs, ys)))
        except error:
            raise Error("replicate " + String(i) + ": " + String(error))
    return estimates^


def resample_paired[statistic: Statistic](
    x: List[Float64], y: List[Float64], draws: IndexMatrix,
) raises -> List[Float64]:
    """Select the same observation columns from both rows for each replicate."""
    _check_pair(x, y)
    return _map_draws[statistic](x, y, draws, draws, [])


def resample_independent[statistic: Statistic](
    x: List[Float64], y: List[Float64], x_draws: IndexMatrix, y_draws: IndexMatrix,
) raises -> List[Float64]:
    """Gather each group separately. Input and draw widths may differ by group."""
    _check_row(x)
    _check_row(y)
    return _map_draws[statistic](x, y, x_draws, y_draws, [])


def resample_clusters[statistic: Statistic](
    x: List[Float64], y: List[Float64], offsets: List[Int], draws: IndexMatrix,
) raises -> List[Float64]:
    """Replicate every paired event in each selected contiguous cluster."""
    _check_pair(x, y)
    if len(offsets) < 2 or offsets[0] != 0 or offsets[len(offsets) - 1] != len(x):
        raise Error("cluster offsets must span all observations")
    for i in range(1, len(offsets)):
        if offsets[i] <= offsets[i - 1]:
            raise Error("cluster offsets must increase strictly")
    return _map_draws[statistic](x, y, draws, draws, offsets)
