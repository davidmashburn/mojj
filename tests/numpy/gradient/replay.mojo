"""Analytic and NumPy 2.5.5 fixtures for the one-dimensional gradient."""

from std.collections import List
from std.math import inf, nan
from std.testing import assert_equal, assert_raises, assert_true

from mojj.nouns import Noun
from mojj import Expr, numpy_gradient
from _checks import check


def _same(x: Noun, y: Noun) raises:
    assert_equal(x.dims(), y.dims())
    assert_true(x.dtype == y.dtype)
    assert_equal(x.float_values, y.float_values)


def vector(var values: List[Float64]) -> Noun:
    return Noun.from_owned_float64(values^)


def exact(name: String, y: Noun, var expected: List[Float64]) raises:
    var bounds = List[Float64](length=len(expected), fill=0)
    check(name, y, vector(expected^), bounds)


def main() raises:
    # y = 2*x*x + 3*x + 1. The quadratic stencil returns 4*x + 3
    # even when the coordinates reverse direction. First-order ends are secants.
    var x = vector([0., 1., -1., 3.])
    var y = vector([1., 6., 0., 28.])
    exact("irregular quadratic", numpy_gradient(y, x, edge_order=2), [3., 7., -1., 15.])
    exact("secants", numpy_gradient(y, x), [5., 7., -1., 7.])

    var square = vector([0., 1., 4., 9.])
    exact("default spacing", numpy_gradient(square), [1., 2., 4., 5.])
    exact("negative spacing", numpy_gradient(square, -2., edge_order=2), [0., -1., -2., -3.])
    exact("two samples", numpy_gradient(vector([1., 2.]), 0.5), [2., 2.])

    # The uniform-coordinate shortcut discards the central sample. One changed
    # interval switches the entire vector to the three-term weighted formula.
    var missing = nan[DType.float64]()
    var values = vector([3., missing, 7., 9.])
    exact("uniform coordinates", numpy_gradient(values, vector([0., 1., 2., 3.])),
          [missing, 2., missing, 2.])
    exact("one irregular interval", numpy_gradient(values, vector([0., 1., 2., 4.])),
          [missing, missing, missing, 1.])

    # Checked against separately rounded NumPy Float64 products and additions.
    var large = vector([1e16, 1e16 + 2., 1e16 + 4., 1e16 + 8.])
    exact("cancellation", numpy_gradient(large, vector([-2., -1., 0.5, 2.]), edge_order=2),
          [2.5, 1.5, 2., 4.])
    var infinity = inf[DType.float64]()
    exact("negative zero spacing", numpy_gradient(vector([0., 1., 4.]), -0., edge_order=2),
          [missing, -infinity, missing])
    exact("signed zero intervals", numpy_gradient(vector([1., 2., 3.]), vector([-0., 0., -0.])),
          [infinity, infinity, infinity])
    exact("opposite intervals", numpy_gradient(vector([1., 2., 5.]), vector([0., 2., 0.])),
          [0.5, missing, -1.5])
    exact("infinite spacing", numpy_gradient(vector([1., -2., 3.]), infinity), [-0., 0., 0.])

    for order in [0, -1, 3, Int.MIN, Int.MAX]:
        with assert_raises(contains="edge_order must be 1 or 2"):
            _ = numpy_gradient(y, edge_order=order)
    for short in [vector([]), vector([0.])]:
        with assert_raises(contains="at least"):
            _ = numpy_gradient(short)
        with assert_raises(contains="at least"):
            _ = numpy_gradient(short, short)
    with assert_raises(contains="at least"):
        _ = numpy_gradient(vector([0., 1.]), edge_order=2)
    with assert_raises(contains="require Float64"):
        _ = numpy_gradient(Noun(List[Int]([1, 2, 3])))
    with assert_raises(contains="one-dimensional"):
        _ = numpy_gradient(Noun(2.))
    with assert_raises(contains="one-dimensional"):
        _ = numpy_gradient(y.with_shape([2, 2]))
    with assert_raises(contains="one coordinate per sample"):
        _ = numpy_gradient(y, vector([0., 1.]))
    with assert_raises(contains="one coordinate per sample"):
        _ = numpy_gradient(y, x.with_shape([2, 2]))
    with assert_raises(contains="require Float64"):
        _ = numpy_gradient(y, Noun(List[Int]([0, 1, 2, 3])))
    x._dimensions = [4]
    with assert_raises(contains="malformed"):
        _ = numpy_gradient(y, x)

    var phrase_y = vector([0., 1., 4., 9.])
    _same(Expr["numpy.gradient"].monad(phrase_y), numpy_gradient(phrase_y))
    var isolated = Expr["numpy.gradient"].monad(phrase_y)
    isolated.float_values[0] = 99.
    assert_equal(phrase_y.float_values[0], 0.)
    assert_equal(Expr["numpy.gradient"].describe(), "numpy.gradient")
    with assert_raises(contains="at least"):
        _ = Expr["numpy.gradient"].monad(vector([0.]))
    with assert_raises(contains="one-dimensional"):
        _ = Expr["numpy.gradient"].monad(Noun(2.))
    with assert_raises(contains="requires one argument"):
        _ = Expr["numpy.gradient"].dyad(phrase_y, phrase_y)
    comptime assert Expr["numpy.gradient axis 0"].ast.error != ""
