"""Typed axis permutations, owned storage and J's partial-axis transpose."""

from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true
from mojj import (
    Expr, Noun, numpy_fliplr, numpy_flipud, numpy_moveaxis, numpy_swapaxes, numpy_transpose
)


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
    var b = numpy_transpose(a)
    assert_equal(b.dims(), [3, 2])
    assert_equal(b.int_values, [1, 4, 2, 5, 3, 6])
    b.int_values[0] = 99
    assert_equal(a.int_values[0], 1)
    var identity = numpy_swapaxes(a, -1, 1)
    identity.int_values[0] = 7
    assert_equal(a.int_values[0], 1)
    var cube = a.with_shape([2, 1, 3])
    assert_equal(numpy_moveaxis(cube, [2, 0], [0, 2]).dims(), [3, 1, 2])
    assert_equal(numpy_moveaxis(cube, -1, 0).int_values, [1, 4, 2, 5, 3, 6])
    assert_equal(numpy_transpose(cube, [1, -1, 0]).dims(), [1, 3, 2])
    assert_equal(Expr["transpose"].dyad(Noun(0), cube).dims(), [1, 3, 2])
    assert_equal(Expr["transpose"].dyad(Noun(0), cube).int_values, [1, 4, 2, 5, 3, 6])

    assert_equal(numpy_moveaxis(cube, 0, [-1]).dims(), [1, 3, 2])
    assert_equal(numpy_moveaxis(cube, [0], -1).dims(), [1, 3, 2])
    var vector = Noun(List[Int]([9, 17]))
    assert_equal(numpy_transpose(vector, 0).int_values, [9, 17])
    with assert_raises(contains="lengths must match"):
        _ = numpy_moveaxis(cube, 0, [1, 2])
    var scalar = numpy_transpose(Noun(True), List[Int]())
    assert_true(scalar.is_scalar() and scalar.bool_value)
    assert_true(numpy_moveaxis(Noun(False), List[Int](), List[Int]()).is_scalar())
    var booleans = Noun(List[Bool]([True, False, True, True])).with_shape([2, 2])
    assert_equal(numpy_swapaxes(booleans, 1, 0).bool_values, [True, True, False, True])
    var snan = UInt64(0xfff0000000001234)
    var bits = List[Float64]([bitcast[DType.float64](snan), -0., 1., 0.])
    var m = numpy_transpose(Noun.from_owned_float64(bits^).with_shape([2, 2]))
    assert_equal(bitcast[DType.uint64](m.float_values[0]), snan)
    assert_equal(bitcast[DType.uint64](m.float_values[2]), UInt64(0x8000000000000000))
    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    assert_equal(numpy_transpose(empty).dims(), [3, 0, 2])
    with assert_raises(contains="axis out of range"):
        _ = numpy_swapaxes(Noun(1), 0, 0)
    with assert_raises(contains="one axis per"):
        _ = numpy_transpose(a, [0])
    with assert_raises(contains="distinct"):
        _ = numpy_transpose(a, [1, -1])
    with assert_raises(contains="lengths must match"):
        _ = numpy_moveaxis(a, [0], [0, 1])
    with assert_raises(contains="distinct"):
        _ = numpy_moveaxis(a, [0, 1], [1, -1])
    with assert_raises(contains="byte count overflows"):
        _ = numpy_transpose(Noun(List[Int]()).with_shape([0, Int.MAX // 8 + 1]))
    with assert_raises(contains="64 dimensions"):
        _ = numpy_transpose(Noun(True).with_shape(List[Int](length=65, fill=1)))
    var invalid = Noun(List[Int]([7, 23]))
    invalid._dimensions = [17]
    with assert_raises(contains="malformed Int64 noun shape"):
        _ = Expr["transpose"].monad(invalid)
    invalid.rank = Int.MAX
    with assert_raises(contains="malformed Int64 noun shape"):
        _ = Expr["transpose"].dyad(Noun(0), invalid)

    _same(Expr["numpy_transpose"].monad(a), numpy_transpose(a))
    assert_equal(Expr["numpy_transpose"].monad(a).dims(), [3, 2])
    assert_equal(Expr["numpy_transpose"].monad(a).int_values, [1, 4, 2, 5, 3, 6])
    assert_equal(Expr["numpy_transpose"].monad(a).int_values[0], 1)
    assert_equal(numpy_fliplr(a).int_values[0], 3)
    assert_equal(numpy_flipud(a).int_values[0], 4)
    var from_transpose = Expr["numpy_transpose"].monad(a)
    from_transpose.int_values[0] = 44
    assert_equal(a.int_values[0], 1)
    assert_equal(Expr["numpy_transpose"].describe(), "numpy_transpose")
    with assert_raises(contains="requires one argument"):
        _ = Expr["numpy_transpose"].dyad(a, a)
    comptime assert Expr["numpy_transpose axis 0"].ast.error != ""
    var phrase_vector = Noun(List[Int]([9, 17]))
    assert_true(Expr["numpy_transpose"].monad(phrase_vector).is_vector())
    assert_equal(Expr["numpy_transpose"].monad(phrase_vector).int_values, [9, 17])
    var phrase_scalar = Noun(True)
    assert_true(Expr["numpy_transpose"].monad(phrase_scalar).is_scalar())
    assert_true(Expr["numpy_transpose"].monad(phrase_scalar).bool_value)
    assert_equal(Expr["numpy_transpose"].monad(empty).dims(), [3, 0, 2])

    print("owned axis permutation replay passed")
