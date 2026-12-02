"""Stable value and index sorting on owned numeric nouns."""

from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true
from mojj import Expr, Noun
from mojj import numpy_argsort, numpy_sort


def _same(x: Noun, y: Noun) raises:
    assert_equal(x.dims(), y.dims())
    assert_true(x.dtype == y.dtype)
    if x.is_bool():
        assert_equal(x.bool_values, y.bool_values)
    elif x.is_int():
        assert_equal(x.int_values, y.int_values)
    else:
        for i in range(len(x.float_values)):
            assert_equal(
                bitcast[DType.uint64](x.float_values[i]), bitcast[DType.uint64](y.float_values[i])
            )


def main() raises:
    var a = Noun(List[Int]([2, Int.MIN, 2, Int.MAX, 0, Int.MIN])).with_shape([2, 3])
    assert_equal(numpy_sort(a).int_values, [Int.MIN, 2, 2, Int.MIN, 0, Int.MAX])
    assert_equal(numpy_argsort(a, -1).int_values, [1, 0, 2, 2, 1, 0])
    assert_equal(numpy_argsort(a, 0).int_values, [0, 0, 1, 1, 1, 0])
    var flat = numpy_argsort(a, None)
    assert_equal(flat.dims(), [6])
    assert_equal(flat.int_values, [1, 5, 4, 0, 2, 3])
    assert_equal(numpy_sort(a, 0).dims(), [2, 3])

    var snan = UInt64(0xfff0000000000137)
    var qnan = UInt64(0x7ff8000000000042)
    var words = List[UInt64]([snan, 0x8000000000000000, qnan, 0, snan, 0xfff0000000000000])
    var floats = List[Float64]()
    for word in words:
        floats.append(bitcast[DType.float64](word))
    var x = Noun.from_owned_float64(floats^)
    var order = numpy_argsort(x)
    assert_equal(order.int_values, [5, 1, 3, 0, 2, 4])
    var sorted_x = numpy_sort(x)
    for i in range(len(words)):
        assert_equal(bitcast[DType.uint64](sorted_x.float_values[i]), words[order.int_values[i]])
    sorted_x.float_values[0] = 42.
    for i in range(len(words)):
        assert_equal(bitcast[DType.uint64](x.float_values[i]), words[i])

    var b = Noun(List[Bool]([True, False, True, False]))
    assert_equal(numpy_sort(b).bool_values, [False, False, True, True])
    assert_equal(numpy_argsort(b).int_values, [1, 3, 0, 2])
    var scalar = Noun(True)
    assert_true(numpy_sort(scalar, None).bool_values[0])
    assert_equal(numpy_sort(scalar, None).dims(), [1])
    assert_equal(numpy_argsort(scalar).int_values, [0])
    assert_equal(numpy_argsort(scalar, 0).dims(), [1])
    with assert_raises(contains="axis out of range"):
        _ = numpy_sort(scalar)
    with assert_raises(contains="axis out of range"):
        _ = numpy_argsort(scalar, 1)
    with assert_raises(contains="axis out of range"):
        _ = numpy_sort(a, Int.MIN)
    var empty = Noun(List[Bool]()).with_shape([0, Int.MAX // 8 + 1])
    assert_equal(numpy_sort(empty).dims(), empty.dims())
    assert_equal(numpy_argsort(empty, None).dims(), [0])
    with assert_raises(contains="output shape byte count overflows"):
        _ = numpy_argsort(empty)
    with assert_raises(contains="64 dimensions"):
        _ = numpy_sort(Noun(1).with_shape(List[Int](length=65, fill=1)), None)
    var malformed = Noun(List[Int]([4]))
    malformed._dimensions = [1]
    with assert_raises(contains="malformed Int64 noun shape"):
        _ = numpy_argsort(malformed)
    malformed = Noun(0)
    malformed.bool_values.append(True)
    with assert_raises(contains="malformed Int64 noun storage"):
        _ = numpy_sort(malformed, None)

    assert_equal(Expr["numpy_sort"].describe(), "numpy_sort")
    assert_equal(Expr["numpy_sort axis 0"].describe(), "numpy_sort axis 0")
    assert_equal(Expr["numpy_sort axis _1"].describe(), "numpy_sort axis _1")
    assert_equal(Expr["numpy_argsort"].describe(), "numpy_argsort")
    assert_equal(Expr["numpy_argsort axis 0"].describe(), "numpy_argsort axis 0")
    assert_equal(Expr["numpy_argsort axis _1"].describe(), "numpy_argsort axis _1")
    _same(Expr["numpy_sort"].monad(a), numpy_sort(a))
    _same(Expr["numpy_sort axis 0"].monad(a), numpy_sort(a, 0))
    _same(Expr["numpy_sort axis _1"].monad(a), numpy_sort(a, -1))
    _same(Expr["numpy_argsort"].monad(a), numpy_argsort(a))
    _same(Expr["numpy_argsort axis 0"].monad(a), numpy_argsort(a, 0))
    _same(Expr["numpy_argsort axis _1"].monad(a), numpy_argsort(a, -1))
    var from_sort = Expr["numpy_sort"].monad(a)
    from_sort.int_values[0] = 99
    assert_equal(a.int_values[0], 2)
    var from_argsort = Expr["numpy_argsort"].monad(a)
    from_argsort.int_values[0] = 99
    assert_equal(a.int_values[0], 2)
    var phrase_empty = Noun(List[Int]()).with_shape([0, 3])
    _same(Expr["numpy_sort"].monad(phrase_empty), numpy_sort(phrase_empty))
    _same(Expr["numpy_argsort axis 0"].monad(phrase_empty), numpy_argsort(phrase_empty, 0))
    _same(Expr["numpy_argsort axis _1"].monad(phrase_empty), numpy_argsort(phrase_empty, -1))
    _same(Expr["numpy_argsort"].monad(x), order)
    _same(Expr["numpy_sort"].monad(x), numpy_sort(x))
    var phrase_sorted = Expr["numpy_sort"].monad(x)
    phrase_sorted.float_values[0] = 42.
    for i in range(len(words)):
        assert_equal(bitcast[DType.uint64](x.float_values[i]), words[i])
    with assert_raises(contains="one argument"):
        _ = Expr["numpy_sort axis 0"].dyad(a, a)
    with assert_raises(contains="one argument"):
        _ = Expr["numpy_argsort"].dyad(a, a)

    print("owned stable sort replay passed")
