"""Expression and axis checks for NumPy predicate reductions."""

from std.collections import List
from std.testing import assert_equal, assert_raises, assert_true

from _checks import check_bool as check
from mojj import Expr, Noun, numpy_isfinite, numpy_isinf, numpy_isnan, numpy_signbit


def main() raises:
    var a2 = Noun(List[Float64]([-0., 2., -3., -4.])).with_shape([2, 2])
    check(Expr["numpy.signbit"].monad(a2), Noun(List[Bool]([True, False, True, True])).with_shape([2, 2]))
    check(Expr["numpy.isfinite"].monad(a2), numpy_isfinite(a2))
    check(Expr["numpy.isinf"].monad(a2), numpy_isinf(a2))
    check(Expr["numpy.isnan"].monad(a2), numpy_isnan(a2))
    check(Expr["numpy.any of numpy.isnan"].monad(a2), Noun(False))
    check(Expr["numpy.all of numpy.isfinite"].monad(a2), Noun(True))
    var count = Expr["numpy.count_nonzero of numpy.signbit"].monad(a2)
    assert_true(count.is_scalar() and count.is_int())
    assert_equal(count.int_value, 3)
    check(Expr["numpy.any atop numpy.signbit"].monad(a2), numpy_signbit(a2))
    assert_equal(Expr["numpy.argmin of numpy.signbit"].monad(a2).as_int(), 1)
    var first = Expr["numpy.argmax axis 0 of numpy.signbit"].monad(a2)
    assert_equal(first.dims(), [2])
    assert_equal(first.int_values, [0, 1])
    var columns = Expr["numpy.count_nonzero axis 0 of numpy.signbit"].monad(a2)
    assert_true(columns.is_int())
    assert_equal(columns.dims(), [2])
    assert_equal(columns.int_values, [2, 1])
    var rows = Expr["numpy.all axis _1 of numpy.signbit"].monad(a2)
    check(rows, Noun(List[Bool]([False, True])))
    var empty_axes = Noun(List[Bool]()).with_shape([2,0,3])
    var empty_all = Expr["numpy.all axis 1 of numpy.isnan"].monad(empty_axes)
    check(empty_all, Noun(List[Bool](length=6, fill=True)).with_shape([2,3]))
    var empty_count = Expr["numpy.count_nonzero axis _2 of numpy.isfinite"].monad(empty_axes)
    assert_true(empty_count.is_int() and empty_count.dims() == List[Int]([2,3]))
    assert_equal(empty_count.int_values, List[Int](length=6, fill=0))
    assert_equal(Expr["numpy.any of numpy.isnan"].describe(), "compose_all(numpy.any, numpy.isnan)")
    comptime assert Expr["numpy.isfinite axis 0"].ast.error != ""
    with assert_raises(contains="numpy_isinf requires one argument"):
        _ = Expr["numpy.isinf"].dyad(a2, a2)
    with assert_raises(contains="numpy_isnan requires one argument"):
        _ = Expr["numpy.any of numpy.isnan"].dyad(a2, a2)
    with assert_raises(contains="Int overflow in square"):
        _ = Expr["numpy.any of square"].monad(Noun(List[Int]([1, Int.MAX])))
    with assert_raises(contains="axis out of range"):
        _ = Expr["numpy.all axis 2 of numpy.isfinite"].monad(a2)
