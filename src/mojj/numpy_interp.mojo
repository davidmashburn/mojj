"""Nonperiodic piecewise linear interpolation on one-dimensional Float64 knots."""

from std.collections import List
from std.math import fma, isnan

from ._numpy_layout import _owned_array, _validate_float64
from .nouns import Noun


def _sample(
    x: Float64, xp: List[Float64], fp: List[Float64], left: Float64, right: Float64,
) -> Float64:
    var last = len(xp) - 1
    if x < xp[0]:
        return left
    if x > xp[last]:
        return right
    # NumPy's single-knot case maps a NaN query to the only sample.
    if last == 0 or x == xp[last]:
        return fp[last]
    if isnan(x):
        return x

    # Maintain xp[lo] <= x < xp[hi], selecting the last exact duplicate.
    var lo = 0
    var hi = last
    while hi - lo > 1:
        var mid = lo + (hi - lo) // 2
        if xp[mid] <= x:
            lo = mid
        else:
            hi = mid
    if x == xp[lo]:
        return fp[lo]

    var slope = (fp[hi] - fp[lo]) / (xp[hi] - xp[lo])
    var value = fma(slope, x - xp[lo], fp[lo])
    if isnan(value):
        # The opposite endpoint can avoid inf - inf or 0 * inf.
        value = fma(slope, x - xp[hi], fp[hi])
        if isnan(value) and fp[lo] == fp[hi]:
            return fp[lo]
    return value


def numpy_interp(
    x: Noun, xp: Noun, fp: Noun, left: Optional[Float64] = None,
    right: Optional[Float64] = None,
) raises -> Noun:
    """Interpolate at each Float64 query, preserving its shape.

    The nonempty knot vectors must have equal lengths. Coordinates must be
    nondecreasing and free of NaNs. An exact query at repeated coordinates
    returns the last corresponding sample. Outside the knots, the default
    fills are the first and last sample. Linear segments use Float64 FMA.
    """
    _validate_float64(x)
    _validate_float64(xp)
    _validate_float64(fp)
    if not xp.is_vector() or not fp.is_vector():
        raise Error("numpy_interp requires one-dimensional knot vectors")
    if xp.length() == 0 or xp.length() != fp.length():
        raise Error("numpy_interp requires nonempty knot vectors of equal length")
    ref knots = xp.float_values
    if isnan(knots[0]):
        raise Error("numpy_interp requires nondecreasing coordinates without NaNs")
    for i in range(1, len(knots)):
        if not (knots[i] >= knots[i - 1]):
            raise Error("numpy_interp requires nondecreasing coordinates without NaNs")

    ref values = fp.float_values
    var low = left.value() if left else values[0]
    var high = right.value() if right else values[len(values) - 1]
    if x.is_scalar():
        return Noun(_sample(x.float_value, knots, values, low, high))
    var out = List[Float64](capacity=x.length())
    for query in x.float_values:
        out.append(_sample(query, knots, values, low, high))
    return _owned_array(out^, x.dims())
