"""Check wrapping integer operations, mask promotion and empty identities."""

from std.collections import List
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, numpy_cumprod, numpy_cumsum, numpy_diff, numpy_prod, numpy_nansum, numpy_nanprod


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

    check(numpy_prod(x, 1), [2], [-2, lo])
    check(Expr["numpy.nanprod axis _1"].monad(x), [2], [-2, lo])
    check(numpy_nansum(x, 0, keepdims=True), [1, 2], [-1, 1])
    assert_equal(numpy_prod(x).as_int(), 0)
    assert_equal(Expr["numpy.prod"].monad(scalar).as_int(), lo)
    check(numpy_prod(empty, 1), [2, 3], [1, 1, 1, 1, 1, 1])
    check(numpy_nanprod(empty, 1, keepdims=True), [2, 1, 3], [1, 1, 1, 1, 1, 1])
    check(numpy_nansum(empty, 1), [2, 3], [0, 0, 0, 0, 0, 0])
    var mask = Noun(List[Bool]([True, True, False, True])).with_shape([2, 2])
    check(Expr["numpy.cumsum axis 1"].monad(mask), [2, 2], [1, 2, 0, 1])
    check(Expr["numpy.cumprod axis _2"].monad(mask), [2, 2], [1, 1, 0, 1])
    check(numpy_cumsum(mask), [4], [1, 2, 2, 3])
    check(numpy_cumprod(mask), [4], [1, 1, 0, 0])
    check(Expr["numpy.prod axis 1"].monad(mask), [2], [1, 0])
    check(Expr["numpy.nansum axis 0"].monad(mask), [2], [1, 2])
    check(numpy_nanprod(mask, 0, keepdims=True), [1, 2], [0, 1])
    var owned = numpy_cumprod(mask)
    owned.int_values[0] = 42
    assert_equal(mask.bool_values, List[Bool]([True, True, False, True]))
    var malformed = Noun(False)
    malformed.float_values.append(0.)
    with assert_raises(contains="malformed Bool"):
        _ = numpy_cumsum(malformed)
    with assert_raises(contains="malformed Bool"):
        _ = numpy_nanprod(malformed)
    with assert_raises(contains="malformed Int64"):
        _ = numpy_prod(broken)
    with assert_raises(contains="malformed Int64"):
        _ = numpy_nansum(broken)
