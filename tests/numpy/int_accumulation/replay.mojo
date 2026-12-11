"""Wrap Int64 scans and first differences at each operation."""

from std.collections import List
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, numpy_cumprod, numpy_cumsum, numpy_diff


def check(actual: Noun, dims: List[Int], atoms: List[Int]) raises:
    assert_true(actual.is_int())
    assert_equal(actual.dims(), dims)
    assert_equal(actual.int_values, atoms)


def main() raises:
    var lo = Int.MIN
    var hi = Int.MAX
    var x = Noun(List[Int]([hi, 2, lo, -1])).with_shape([2, 2])
    check(numpy_cumsum(x), [4], [hi, lo + 1, 1, 0])
    check(Expr["numpy.cumsum axis _2"].monad(x), [2, 2], [hi, 2, -1, 1])
    check(Expr["numpy.cumprod"].monad(x), [4], [hi, -2, 0, 0])
    check(numpy_cumprod(x, -1), [2, 2], [hi, -2, lo, lo])
    check(numpy_diff(x), [2, 1], [lo + 3, hi])
    check(Expr["numpy.diff axis 0"].monad(x), [1, 2], [1, -3])
    check(x, [2, 2], [hi, 2, lo, -1])
    var scalar = Noun(lo)
    check(numpy_cumsum(scalar, -1), [1], [lo])
    check(numpy_cumprod(scalar), [1], [lo])
    with assert_raises(contains="requires an array"):
        _ = numpy_diff(scalar)
    var empty = Noun(List[Int]()).with_shape([2, 0, 3])
    check(numpy_diff(empty, 1), [2, 0, 3], [])
    check(numpy_cumsum(empty, 2), [2, 0, 3], [])
    check(numpy_cumprod(empty), [0], [])
    with assert_raises(contains="axis out of range"):
        _ = numpy_cumprod(empty, 3)
    var broken = Noun(0)
    broken.int_values.append(9)
    with assert_raises(contains="malformed Int64"):
        _ = numpy_cumsum(broken)
    with assert_raises(contains="malformed Int64"):
        _ = numpy_diff(broken)
