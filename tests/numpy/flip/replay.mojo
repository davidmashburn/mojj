"""Owned axis flips and the numpy.flip monadic phrase leave input storage unchanged."""

from std.testing import assert_equal, assert_raises, assert_true
from mojj import Expr, Noun, numpy_flip, numpy_fliplr, numpy_flipud


def _same(x: Noun, y: Noun) raises:
    assert_equal(x.dims(), y.dims())
    assert_true(x.dtype == y.dtype)
    if x.is_bool():
        assert_equal(x.bool_values, y.bool_values)
    elif x.is_int():
        assert_equal(x.int_values, y.int_values)
    else:
        assert_equal(x.float_values, y.float_values)


def main() raises:
    var a = Noun(List[Int]([1, 2, 3, 4, 5, 6])).with_shape([2, 3])
    var ud = numpy_flipud(a)
    assert_equal(ud.int_values, [4, 5, 6, 1, 2, 3])
    ud.int_values[0] = 99
    assert_equal(a.int_values[0], 1)
    var lr = numpy_fliplr(a)
    assert_equal(lr.int_values, [3, 2, 1, 6, 5, 4])
    lr.int_values[0] = 11
    assert_equal(a.int_values[0], 1)
    var all_axes = numpy_flip(a)
    assert_equal(all_axes.int_values, [6, 5, 4, 3, 2, 1])
    all_axes.int_values[0] = 22
    assert_equal(a.int_values[0], 1)
    _ = numpy_flip(a, [0])
    assert_equal(a.int_values, [1, 2, 3, 4, 5, 6])
    var cube = a.with_shape([2, 1, 3])
    _ = numpy_flip(cube, 2)  # swap path along the last axis
    assert_equal(cube.int_values[0], 1)
    with assert_raises(contains="distinct"):
        _ = numpy_flip(a, [0, 0])
    var scalar = numpy_flip(Noun(7))
    assert_true(scalar.is_scalar() and scalar.int_value == 7)

    assert_equal(Expr["numpy.flip"].describe(), "numpy.flip")
    assert_equal(Expr["numpy.flip axis 0"].describe(), "numpy.flip axis 0")
    assert_equal(Expr["numpy.flip axis _1"].describe(), "numpy.flip axis _1")
    _same(Expr["numpy.flip"].monad(a), numpy_flip(a))
    _same(Expr["numpy.flip axis 0"].monad(a), numpy_flip(a, 0))
    _same(Expr["numpy.flip axis _1"].monad(a), numpy_flip(a, -1))
    _same(Expr["numpy.flip axis 1"].monad(cube), numpy_flip(cube, 1))
    var from_phrase = Expr["numpy.flip"].monad(a)
    from_phrase.int_values[0] = 55
    assert_equal(a.int_values[0], 1)

    var empty = Noun(List[Int]()).with_shape([0, 3])
    _same(Expr["numpy.flip"].monad(empty), numpy_flip(empty))
    _same(Expr["numpy.flip axis 0"].monad(empty), numpy_flip(empty, 0))
    assert_true(Expr["numpy.flip"].monad(Noun(9)).is_scalar())
    assert_true(Expr["numpy.flip axis 0"].monad(Noun(List[Int]([8])).with_shape([1])).is_vector())

    _same(Expr["numpy.flipud"].monad(a), numpy_flipud(a))
    assert_equal(Expr["numpy.flipud"].monad(a).int_values, [4, 5, 6, 1, 2, 3])
    assert_equal(numpy_fliplr(a).int_values[0], 3)
    var vec = Noun(List[Int]([1, 2, 3]))
    assert_equal(Expr["numpy.flipud"].monad(vec).int_values, [3, 2, 1])
    var from_flipud = Expr["numpy.flipud"].monad(a)
    from_flipud.int_values[0] = 77
    assert_equal(a.int_values[0], 1)
    assert_equal(Expr["numpy.flipud"].describe(), "numpy.flipud")
    with assert_raises(contains="requires one argument"):
        _ = Expr["numpy.flipud"].dyad(a, a)
    with assert_raises(contains="axis out of range"):
        _ = Expr["numpy.flipud"].monad(Noun(7))
    comptime assert Expr["numpy.flipud axis 0"].ast.error != ""

    _same(Expr["numpy.fliplr"].monad(a), numpy_fliplr(a))
    assert_equal(Expr["numpy.fliplr"].monad(a).int_values, [3, 2, 1, 6, 5, 4])
    assert_equal(Expr["numpy.fliplr"].monad(a).int_values[0], 3)
    assert_equal(numpy_flipud(a).int_values[0], 4)
    with assert_raises(contains="axis out of range"):
        _ = Expr["numpy.fliplr"].monad(vec)
    with assert_raises(contains="axis out of range"):
        _ = Expr["numpy.fliplr"].monad(Noun(7))
    var from_fliplr = Expr["numpy.fliplr"].monad(a)
    from_fliplr.int_values[0] = 88
    assert_equal(a.int_values[0], 1)
    assert_equal(Expr["numpy.fliplr"].describe(), "numpy.fliplr")
    with assert_raises(contains="requires one argument"):
        _ = Expr["numpy.fliplr"].dyad(a, a)
    comptime assert Expr["numpy.fliplr axis 0"].ast.error != ""

    print("owned numpy flip replay passed")
