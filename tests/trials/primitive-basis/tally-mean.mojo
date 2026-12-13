"""Check the tally recipes and both valences of mean at their public entry points.

Run: pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/tally-mean.mojo
"""
from std.collections import List
from std.math import inf
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun
from mojj._session import Session, evaluate


comptime TALLY = "(head of shape) plus ((less bind 1) of head of shape of shape)"
comptime MEAN = "sum divide (" + TALLY + ")"
# The same count-vector recipe used by copy-gather.mojo.
comptime COPY_ITEMS = "((plus insert of ((plus insert prefix) (less_equal table) (iota of (plus insert)))) of left) gather right"


def check_count(actual: Noun, expected: Int) raises:
    assert_equal(actual.rank, 0)
    assert_equal(actual.dims(), List[Int]())
    assert_equal(actual.length(), 1)
    assert_equal(actual.as_int(), expected)


def check_tally(source: Noun, expected: Int) raises:
    check_count(Expr["tally"].monad(source), expected)
    check_count(Expr["head of (append bind 1) of shape"].monad(source), expected)
    check_count(Expr[TALLY].monad(source), expected)


def check_float_bits(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_float64() and expected.is_float64())
    assert_equal(actual.rank, expected.rank)
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.length(), expected.length())
    for index in range(expected.length()):
        assert_equal(
            bitcast[DType.uint64](actual.at(index).as_float()),
            bitcast[DType.uint64](expected.at(index).as_float()),
        )


def check_mean(source: Noun) raises:
    check_float_bits(Expr[MEAN].monad(source), Expr["mean"].monad(source))


def check_monadic_contexts() raises:
    var data = Noun(List[Int]([1, 3, 5, 7])).with_shape([2, 2])
    check_count(Expr["minus @ (" + TALLY + ")"].monad(data), -2)
    for counts in [
        Expr["(" + TALLY + ") rank 1"].monad(data),
        Expr["tally rank 1"].monad(data),
    ]:
        assert_equal(counts.dims(), List[Int]([2]))
        assert_equal(counts.as_ints(), List[Int]([2, 2]))
    for counts in [
        Expr["(" + TALLY + ") prefix"].dyad(Noun(2), Noun(List[Int]([1, 3, 5, 7]))),
        Expr["tally prefix"].dyad(Noun(2), Noun(List[Int]([1, 3, 5, 7]))),
    ]:
        assert_equal(counts.dims(), List[Int]([3]))
        assert_equal(counts.as_ints(), List[Int]([2, 2, 2]))
    check_float_bits(
        Expr["(" + MEAN + ") rank 1"].monad(data),
        Expr["mean rank 1"].monad(data),
    )
    var vector = Noun(List[Float64]([1.0, -1e16, 1e16, -0.0, 2.0]))
    check_float_bits(
        Expr["sum of ((" + MEAN + ") prefix)"].dyad(Noun(2), vector),
        Expr["sum of (mean prefix)"].dyad(Noun(2), vector),
    )


def check_shapes() raises:
    for scalar in [Noun(False), Noun(Int.MIN), Noun(-0.0)]:
        check_tally(scalar, 1)
        check_mean(scalar)
    for values in [
        Noun(List[Bool]([True, False, True, True, False, True])),
        Noun(List[Int]([1, 2, 3, 4, 5, 6])),
        Noun(List[Float64]([1.0, -0.0, 3.0, -4.0, 5.0, 6.0])),
    ]:
        for dims in [
            List[Int]([6]), List[Int]([2, 3]), List[Int]([3, 2]),
            List[Int]([2, 1, 3]), List[Int]([1, 2, 1, 3, 1]),
        ]:
            var source = values.with_shape(dims)
            check_tally(source, dims[0])
            check_mean(source)

    for empty in [Noun(List[Bool]()), Noun(List[Int]()), Noun(List[Float64]())]:
        for dims in [
            List[Int]([0]), List[Int]([2, 0]), List[Int]([0, 2]),
            List[Int]([0, 2, 3]), List[Int]([2, 0, 3]), List[Int]([2, 3, 0]),
            List[Int]([2, Int.MAX, Int.MAX, 0]),
        ]:
            var source = empty.with_shape(dims)
            check_tally(source, dims[0])
            check_mean(source)
        # Metadata-only: the leading extent need not fit in Float64 exactly.
        check_tally(empty.with_shape([Int.MAX, 0, Int.MAX]), Int.MAX)
        var high_rank = List[Int](length=128, fill=1)
        high_rank[0] = Int.MAX
        high_rank[127] = 0
        check_tally(empty.with_shape(high_rank), Int.MAX)


def check_mean_bits_and_errors() raises:
    var first_nan = bitcast[DType.float64](UInt64(0x7ff8000000001111))
    var second_nan = bitcast[DType.float64](UInt64(0xfff0000000002222))
    for values in [
        Noun(List[Float64]([-0.0])),
        Noun(List[Float64]([1.0, 1e16, -1e16])),
        Noun(List[Float64]([first_nan, second_nan])),
        Noun(List[Float64]([inf[DType.float64](), -inf[DType.float64]()])),
    ]:
        check_mean(values)
        check_mean(values.with_shape([values.length(), 1]))
        check_float_bits(
            Expr["(" + MEAN + ") of square"].monad(values),
            Expr["mean of square"].monad(values),
        )
    var overflow = Noun(List[Int]([Int.MAX, 1]))
    with assert_raises(contains="Int overflow in addition"):
        _ = Expr["mean"].monad(overflow)
    with assert_raises(contains="Int overflow in addition"):
        _ = Expr[MEAN].monad(overflow)
    var cell_overflow = Noun(List[Float64]()).with_shape([0, Int.MAX, Int.MAX])
    with assert_raises(contains="shape atom count overflows Int"):
        _ = Expr["mean"].monad(cell_overflow)
    with assert_raises(contains="shape atom count overflows Int"):
        _ = Expr[MEAN].monad(cell_overflow)


def check_optimized_map[mapping: StringLiteral](x: Noun, env: Session) raises:
    comptime Candidate = "(" + MEAN + ")"
    check_float_bits(
        Expr[Candidate + " of " + mapping].monad(x),
        Expr["mean of " + mapping].monad(x),
    )
    comptime difference = " " + mapping + " x - y"
    check_float_bits(
        evaluate[Candidate + difference](env),
        evaluate["mean" + difference](env),
    )


def check_optimized_mean() raises:
    var quiet_nan = bitcast[DType.float64](UInt64(0x7ff8000000001111))
    var signaling_nan = bitcast[DType.float64](UInt64(0xfff0000000002222))
    var infinity = inf[DType.float64]()
    var atoms = List[Float64]([
        0.0, -0.0, 5e-324, quiet_nan, signaling_nan,
        infinity, -infinity, 1e308, -1e308,
    ])
    comptime Candidate = "(" + MEAN + ")"
    var env = Session()
    for a in atoms:
        for b in atoms:
            for c in atoms:
                var x = Noun(List[Float64]([a, b, c]))
                var y = Noun(List[Float64]([b, c, a]))
                env.assign("x", x.copy())
                env.assign("y", y^)
                check_optimized_map["abs"](x, env)
                check_optimized_map["divide"](x, env)
                check_optimized_map["square"](x, env)
                check_float_bits(
                    evaluate["sum 2 " + Candidate + " prefix x"](env),
                    evaluate["sum 2 mean prefix x"](env),
                )


def check_dyadic_counterexamples() raises:
    comptime CANDIDATE = "sum divide (" + COPY_ITEMS + ")"
    var rows = Noun(List[Int]([10, 20, 30]))
    var valid = Noun(List[Int]([2, 0, 1]))
    check_float_bits(Expr[CANDIDATE].dyad(valid, rows), Expr["mean"].dyad(valid, rows))

    var wrong_length = Noun(List[Int]([2, 0]))
    with assert_raises(contains="copy count and item lengths disagree"):
        _ = Expr["mean"].dyad(wrong_length, rows)
    check_float_bits(
        Expr[CANDIDATE].dyad(wrong_length, rows),
        Noun(List[Float64]([1.2, 2.2, 3.2, 1.0, 2.0, 3.0])).with_shape([2, 3]),
    )

    var pair = Noun(List[Int]([10, 20]))
    var negative = Noun(List[Int]([-1, 3]))
    with assert_raises(contains="copy counts must be nonnegative"):
        _ = Expr["mean"].dyad(negative, pair)
    check_float_bits(
        Expr[CANDIDATE].dyad(negative, pair),
        Noun(List[Float64]([0.45, 0.95, 0.65, 1.15])).with_shape([2, 2]),
    )


def main() raises:
    check_shapes()
    check_monadic_contexts()
    check_mean_bits_and_errors()
    check_optimized_mean()
    check_dyadic_counterexamples()
    print("Tally and monadic mean agree on shape, dtype, exact atoms and checked errors.")
    print("Dyadic mean rejects two inputs accepted by the count-vector gather substitution.")
