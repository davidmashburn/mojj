"""Check both stable tie policies against binary insertion search."""

from std.math import inf, nan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, NumpySearchSide, numpy_searchsorted


comptime LOWER = "(shape of right) reshape (((shape of (ravel of right)) take ((numpy.argsort of numpy.argsort) of ((ravel of right) append left))) minus ((numpy.argsort of numpy.argsort) of (ravel of right)))"
comptime UPPER = "(shape of right) reshape (((shape of left) drop ((numpy.argsort of numpy.argsort) of (left append (ravel of right)))) minus ((numpy.argsort of numpy.argsort) of (ravel of right)))"


def same(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_int() and expected.is_int())
    assert_equal(actual.dims(), expected.dims())
    if expected.is_scalar():
        assert_equal(actual.int_value, expected.int_value)
    else:
        assert_equal(actual.int_values, expected.int_values)


def check(source: Noun, queries: Noun) raises:
    same(Expr[LOWER].dyad(source, queries), numpy_searchsorted(source, queries))
    same(Expr[UPPER].dyad(source, queries),
         numpy_searchsorted(source, queries, NumpySearchSide.RIGHT))


def main() raises:
    var checked = 0
    for n in range(6):
        for neg in range(n + 1):
            for zeros in range(n + 1 - neg):
                var values = List[Int]()
                for i in range(n):
                    values.append(-1 if i < neg else 0 if i < neg + zeros else 1)
                var source = Noun(values^)
                var count = 1
                for length in range(5):
                    for code in range(count):
                        var keys = List[Int]()
                        var digits = code
                        for _ in range(length):
                            keys.append(digits % 3 - 1)
                            digits //= 3
                        check(source, Noun(keys^))
                        checked += 1
                    count *= 3
    assert_equal(checked, 6776)
    var large = (1 << 53) + 1
    var ints = Noun(List[Int]([Int.MIN, -1, 0, large - 1, large, large, Int.MAX]))
    check(ints, Noun(List[Int]([large, large - 1, large, Int.MIN, -2, Int.MAX])).with_shape([2, 3]))
    check(ints, Noun(large))
    check(ints, Noun(List[Int]()).with_shape([Int.MAX, 0, 2]))
    var deep = List[Int](length=65, fill=1)
    check(ints, Noun(List[Int]([0])).with_shape(deep))
    var a = bitcast[DType.float64](UInt64(0x7ff8000000000001))
    var b = bitcast[DType.float64](UInt64(0xfff800000000abcd))
    var tiny = bitcast[DType.float64](UInt64(1))
    var infinity = inf[DType.float64]()
    var floats = Noun(List[Float64]([-infinity, -tiny, -0., 0., -0., tiny, infinity, a, b]))
    check(floats, Noun(List[Float64]([b, 0., a, -0., -infinity, tiny, infinity, -tiny])).with_shape([2, 2, 2]))
    check(floats, Noun(nan[DType.float64]()))
    check(floats, Noun(List[Float64]()))
    check(Noun(List[Float64]()), Noun(-0.))

    # Two counterexamples outside the promised domain.
    var bools = Noun(List[Bool]([False, True]))
    with assert_raises():
        _ = numpy_searchsorted(bools, Noun(True))
    same(Expr[LOWER].dyad(bools, Noun(True)), Noun(1))
    var unsorted = Noun(List[Int]([2, 0]))
    same(numpy_searchsorted(unsorted, Noun(1)), Noun(2))
    same(Expr[LOWER].dyad(unsorted, Noun(1)), Noun(1))
    print(checked, "vector pairs and 8 boundaries, both sides, 2 counterexamples")
