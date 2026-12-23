"""Shared Int64 arithmetic controls. Expected values come from NumPy 2.5.5."""

from std.testing import assert_equal, assert_raises, assert_true
from mojj import Expr, Noun
from mojj.numpy_unary import UnaryRegistry


def check_int[word: StringLiteral, typed: def(Noun) raises thin -> Noun](
    expected: List[Int],
) raises:
    var values: List[Int] = [
        Int.MIN, -9007199254740993, -3037000500, -3, 0, 2, 9007199254740993, Int.MAX,
    ]
    for i in range(len(values)):
        assert_equal(typed(Noun(values[i])).as_int(), expected[i])
        assert_equal(Expr[word].monad(Noun(values[i])).as_int(), expected[i])
    var source = Noun(values.copy()).with_shape([2, 2, 2])
    var empty = Noun(List[Int]()).with_shape([2, 0, 3])
    for y in [source.copy(), Noun(values.copy()), empty^]:
        for result in [
            typed(y), Expr[word].monad(y), UnaryRegistry.run(UnaryRegistry.index(String(word)), y),
        ]:
            assert_true(result.is_int())
            assert_equal(result.dims(), y.dims())
            if y.length():
                assert_equal(result.int_values, expected)
            else:
                assert_equal(result.length(), 0)
    # Compiled composition has its own fast paths. The inner argsort
    # returns Int64 even though the original input is Float64.
    var floats = Noun(List[Float64]([2., 0., 1., -1., 2., 0.])).with_shape([2, 3])
    var indices = Noun(List[Int]([1, 2, 0, 0, 2, 1])).with_shape([2, 3])
    var composed = Expr[word + " of numpy.argsort"].monad(floats)
    assert_true(composed.is_int() and composed.same_shape(indices))
    assert_equal(composed.int_values, typed(indices).int_values)
    # These small indices keep the independent integer fold in range.
    var total = 0
    for atom in composed.int_values:
        total += atom
    var reduced = Expr["numpy.sum of " + word].monad(indices)
    assert_true(reduced.is_scalar() and reduced.is_int())
    assert_equal(reduced.as_int(), total)
    with assert_raises(contains="Float64"):
        _ = Expr["numpy.mean of " + word].monad(indices)
    var copy = typed(source)
    copy.int_values[0] = 42
    assert_equal(source.int_values, values)
    source.float_values.append(1.)
    with assert_raises(contains="malformed Int64"):
        _ = typed(source)
    with assert_raises(contains="malformed Int64"):
        _ = Expr[word].monad(source)


def reject_bool[word: StringLiteral, typed: def(Noun) raises thin -> Noun]() raises:
    for y in [Noun(True), Noun(List[Bool]()), Noun(List[Bool]([False, True]))]:
        with assert_raises(contains="Float64"):
            _ = typed(y)
        with assert_raises(contains="Float64"):
            _ = Expr[word].monad(y)
