"""Sampled first derivatives of one-dimensional Float64 data."""

from std.collections import List

from ._float64 import _rounded_product
from ._numpy_layout import _validate_float64
from .nouns import Noun


def _validate_samples(y: Noun, edge_order: Int) raises:
    _validate_float64(y)
    if not y.is_vector():
        raise Error("numpy_gradient requires a one-dimensional vector")
    if edge_order != 1 and edge_order != 2:
        raise Error("numpy_gradient edge_order must be 1 or 2")
    if y.length() <= edge_order:
        raise Error("numpy_gradient requires at least edge_order + 1 samples")


def _weighted(
    y: List[Float64], i: Int, a: Float64, b: Float64, c: Float64,
) -> Float64:
    # NumPy evaluates each product separately before the two additions.
    return (
        _rounded_product(a, y[i]) + _rounded_product(b, y[i + 1])
    ) + _rounded_product(c, y[i + 2])


def _uniform(y: List[Float64], dx: Float64, edge_order: Int) -> Noun:
    var last = len(y) - 1
    var out = List[Float64](capacity=len(y))
    if edge_order == 1:
        out.append((y[1] - y[0]) / dx)
    else:
        out.append(_weighted(y, 0, -1.5 / dx, 2.0 / dx, -0.5 / dx))
    for i in range(1, last):
        out.append((y[i + 1] - y[i - 1]) / (2.0 * dx))
    if edge_order == 1:
        out.append((y[last] - y[last - 1]) / dx)
    else:
        out.append(_weighted(y, last - 2, 0.5 / dx, -2.0 / dx, 1.5 / dx))
    return Noun.from_owned_float64(out^)


def _nonuniform(y: List[Float64], x: List[Float64], edge_order: Int) -> Noun:
    var last = len(y) - 1
    var out = List[Float64](capacity=len(y))
    var left = x[1] - x[0]
    if edge_order == 1:
        out.append((y[1] - y[0]) / left)
    else:
        var right = x[2] - x[1]
        var span = left + right
        out.append(_weighted(
            y, 0, -(_rounded_product(2.0, left) + right) / (left * span),
            span / (left * right), -left / (right * span),
        ))
    for i in range(1, last):
        var right = x[i + 1] - x[i]
        var span = left + right
        out.append(_weighted(
            y, i - 1, -right / (left * span), (right - left) / (left * right),
            left / (right * span),
        ))
        left = right
    if edge_order == 1:
        out.append((y[last] - y[last - 1]) / left)
    else:
        var right = left
        var penultimate = x[last - 1] - x[last - 2]
        var span = right + penultimate
        out.append(_weighted(
            y, last - 2, right / (penultimate * span), -span / (penultimate * right),
            (_rounded_product(2.0, right) + penultimate) / (right * span),
        ))
    return Noun.from_owned_float64(out^)


def numpy_gradient(y: Noun, spacing: Float64 = 1.0, *, edge_order: Int = 1) raises -> Noun:
    """Differentiate a Float64 vector with uniform NumPy Float64 spacing.

    Edge orders 1 and 2 require at least two and three samples respectively.
    Zero and nonfinite spacing follow IEEE arithmetic.
    """
    _validate_samples(y, edge_order)
    return _uniform(y.float_values, spacing, edge_order)


def numpy_gradient(y: Noun, coordinates: Noun, *, edge_order: Int = 1) raises -> Noun:
    """Differentiate using one Float64 coordinate per sample in the given order.

    Exactly equal successive intervals use the uniform-spacing formula.
    Repeated and nonmonotone coordinates retain their arithmetic results.
    """
    _validate_samples(y, edge_order)
    _validate_float64(coordinates)
    if not coordinates.is_vector() or coordinates.length() != y.length():
        raise Error("numpy_gradient requires one coordinate per sample in a vector")
    ref x = coordinates.float_values
    var first = x[1] - x[0]
    for i in range(1, len(x) - 1):
        if x[i + 1] - x[i] != first:
            return _nonuniform(y.float_values, x, edge_order)
    return _uniform(y.float_values, first, edge_order)
