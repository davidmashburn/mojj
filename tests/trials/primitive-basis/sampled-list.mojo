"""Compare List[Float64] operations with their point-free array definitions."""

from std.collections import List
from std.testing import assert_raises

import mojj as jj
from test_reference_expr import same


def _check[optimize: Bool](y: List[Float64], x: List[Float64], dx: Float64) raises:
    var samples = jj.Noun(y.copy())
    var coordinates = jj.Noun(x.copy())
    comptime Difference = jj.Expr["behead minus curtail", optimize=optimize]
    same(Difference.monad(samples), jj.Noun(jj.diff(y)))
    # Uniform spacing is a scalar. Coordinate differences give one width per panel.
    var widths = Difference.monad(coordinates)
    same(widths, jj.Noun(jj.diff(x)))
    comptime Panels = jj.Expr[
        "halve of (left times ((behead plus curtail) of right))", optimize=optimize
    ]
    var uniform = Panels.dyad(jj.Noun(dx), samples)
    var irregular = Panels.dyad(widths, samples)
    comptime Total = jj.Expr["numpy.sum", optimize=optimize]
    same(Total.monad(uniform), jj.Noun(jj.trapezoid(y, dx)))
    same(Total.monad(irregular), jj.Noun(jj.trapezoid(y, x)))
    if len(y) == 0:
        return
    comptime Prefix = jj.Expr["numpy.cumsum", optimize=optimize]
    var u = Prefix.monad(uniform)
    var v = Prefix.monad(irregular)
    same(u, jj.Noun(jj.cumulative_trapezoid(y, dx)))
    same(v, jj.Noun(jj.cumulative_trapezoid(y, x)))
    # Initial zero is a leading item. Adding it to the first panel loses -0.
    comptime Prepend = jj.Expr["append", optimize=optimize]
    for zero in List[Float64]([0.0, -0.0]):
        same(Prepend.dyad(jj.Noun(zero), u), jj.Noun(jj.cumulative_trapezoid(y, dx, initial=zero)))
        same(Prepend.dyad(jj.Noun(zero), v), jj.Noun(jj.cumulative_trapezoid(y, x, initial=zero)))


def _case(y: List[Float64], x: List[Float64], dx: Float64) raises:
    _check[True](y, x, dx)
    _check[False](y, x, dx)


def main() raises:
    _case([], [], 1.0)
    _case([-0.0], [1.0], -0.0)
    _case([-0.0, -0.0, 0.0, -0.0], [-0.0, 0.0, -0.0, -1.0], 1.0)
    _case([1.0, -3.0, 5.0, 2.0], [4.0, 2.0, 2.0, 7.0], -0.25)
    _case([1.0e308, 1.0e308, -1.0e308], [0.0, 0.5, 2.0], 0.5)
    _case([1.0e16, 2.0, -1.0e16, 1.0, 1.0], [0.0, 1.0, 4.0, 4.5, 0.0], 0.1)
    for count in range(128, 131):
        var y = List[Float64]()
        var x = List[Float64]()
        for i in range(count):
            x.append(Float64(i * i) / 10.0)
            y.append(Float64(i % 7 - 3) / 3.0)
        _case(y, x, -0.125)
    var empty = List[Float64]()
    var single = List[Float64]([1.0])
    with assert_raises(contains="at least one sample"):
        _ = jj.cumulative_trapezoid(empty)
    with assert_raises(contains="one coordinate per sample"):
        _ = jj.trapezoid(single, empty)
    with assert_raises(contains="one coordinate per sample"):
        _ = jj.cumulative_trapezoid(single, empty)
    with assert_raises(contains="zero or None"):
        _ = jj.cumulative_trapezoid(single, initial=1.0)
