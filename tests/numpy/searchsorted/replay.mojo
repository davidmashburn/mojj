"""Python-free checks of both insertion bounds and the public input contract."""

from std.collections import List
from std.math import inf
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, NumpySearchSide, numpy_searchsorted


def expect(result: Noun, expected: Noun) raises:
    assert_true(result.is_int() and result.same_shape(expected))
    if result.is_scalar():
        assert_equal(result.int_value, expected.int_value)
    else:
        assert_equal(result.int_values, expected.int_values)


def main() raises:
    var high = inf[DType.float64]()
    var nan1 = bitcast[DType.float64](UInt64(0xfff0000000000021))
    var nan2 = bitcast[DType.float64](UInt64(0x7ff8000000000003))
    var a = Noun(List[Float64]([-high, -1., -0., 0., 0., 2., high, nan1, nan2]))
    var keys = Noun(List[Float64]([nan2, 0., -0., -high, high, 1.])).with_shape([1, 2, 3])
    expect(numpy_searchsorted(a, keys), Noun(List[Int]([7, 2, 2, 0, 6, 5])).with_shape([1, 2, 3]))
    expect(numpy_searchsorted(a, keys, NumpySearchSide.RIGHT),
           Noun(List[Int]([9, 5, 5, 1, 7, 5])).with_shape([1, 2, 3]))
    var ints = Noun(List[Int]([Int.MIN, 1 << 53, (1 << 53) + 1, Int.MAX, Int.MAX]))
    expect(numpy_searchsorted(ints, Noun((1 << 53) + 1)), Noun(2))
    expect(numpy_searchsorted(ints, Noun(Int.MAX), NumpySearchSide.RIGHT), Noun(5))
    var empty = Noun(List[Int]())
    expect(numpy_searchsorted(empty, Noun(Int.MIN)), Noun(0))
    expect(numpy_searchsorted(empty, empty.with_shape([2, 0, 3])), empty.with_shape([2, 0, 3]))
    with assert_raises(contains="one-dimensional"):
        _ = numpy_searchsorted(Noun(0), empty)
    with assert_raises(contains="one-dimensional"):
        _ = numpy_searchsorted(ints.with_shape([1, 5]), empty)
    with assert_raises(contains="matching Float64 or Int64"):
        _ = numpy_searchsorted(a, Noun(0))
    with assert_raises(contains="matching Float64 or Int64"):
        _ = numpy_searchsorted(Noun(List[Bool]([False, True])), Noun(True))
    with assert_raises(contains="unknown NumPy search side"):
        _ = numpy_searchsorted(empty, empty, NumpySearchSide(99))
    with assert_raises(contains="malformed Float64 noun shape"):
        keys.rank = 2
        _ = numpy_searchsorted(a, keys)
    ints.bool_values.append(True)
    with assert_raises(contains="malformed Int64 noun storage"):
        _ = numpy_searchsorted(ints, empty)
    var sorted_vec = Noun(List[Float64]([1., 2., 2., 3.]))
    var probe = Noun(List[Float64]([2., 3.]))
    var phrase = Expr["numpy_searchsorted"].dyad(sorted_vec, probe)
    expect(phrase, numpy_searchsorted(sorted_vec, probe))
    assert_equal(phrase.int_values[0], 1)
    var right = numpy_searchsorted(sorted_vec, probe, NumpySearchSide.RIGHT)
    expect(right, Noun(List[Int]([3, 4])))
    assert_equal(right.int_values[0], 3)
    var isolated = Expr["numpy_searchsorted"].dyad(sorted_vec, probe)
    isolated.int_values[0] = 99
    assert_equal(sorted_vec.float_values[0], 1.)
    assert_equal(Expr["numpy_searchsorted"].describe(), "numpy_searchsorted")
    with assert_raises(contains="requires two arguments"):
        _ = Expr["numpy_searchsorted"].monad(sorted_vec)
    with assert_raises(contains="one-dimensional"):
        _ = Expr["numpy_searchsorted"].dyad(sorted_vec.with_shape([1, 4]), probe)
    comptime assert Expr["numpy_searchsorted axis 0"].ast.error != ""
