from std.collections import List
from std.math import copysign, isnan
from std.random import random_float64, seed
from std.testing import assert_equal, assert_raises, assert_true
from mojj import (
    Add, Map, Mean, MeanFold, Negate, ScalarOp, Scale, SharedReduce, Square,
    StreamingFold, StridedView, Sum, SumFold,
)


struct Last(StreamingFold):
    var value: Float64

    def __init__(out self):
        self.value = -1.0

    def update(mut self, value: Float64):
        self.value = value

    def finish(self, count: Int) -> Float64:
        return self.value

    @staticmethod
    def describe() -> String:
        return "last"


struct _AddOne(StreamingFold):
    # Independent of SumFold's rounding boundary. The shared transform must
    # complete before this addition, even when both methods are inlined.
    var value: Float64

    def __init__(out self):
        self.value = 0.

    def update(mut self, value: Float64):
        self.value = value + 1.

    def finish(self, count: Int) -> Float64:
        return self.value

    @staticmethod
    def describe() -> String:
        return "add_one"


struct _Draw(ScalarOp):
    @staticmethod
    def apply(x: Float64) -> Float64:
        return x + random_float64(0, 1)

    @staticmethod
    def describe() -> String:
        return "draw"


struct _Reject[message: StringLiteral](StreamingFold):
    def __init__(out self):
        pass

    def update(mut self, value: Float64) raises:
        raise Error(String(Self.message) + " update")

    def finish(self, count: Int) raises -> Float64:
        raise Error(String(Self.message) + " finish")

    @staticmethod
    def describe() -> String:
        return String(Self.message)


def test_shared_transform() raises:
    # Replay the same RNG stream to make each transform call observable.
    var values: List[Float64] = [1., 3., 7.]
    seed(37)
    var expected = 0.0
    for index in reversed(range(len(values))):
        expected = _Draw.apply(values[index]) + expected
    var next_draw = random_float64(0, 1)

    seed(37)
    var result = SharedReduce[SumFold[], SumFold[], _Draw].evaluate(values)
    assert_equal(result[0], expected)
    assert_equal(result[1], expected)
    assert_equal(random_float64(0, 1), next_draw)


def test_error_order() raises:
    comptime Left = _Reject["left"]
    comptime Right = _Reject["right"]
    var singleton: List[Float64] = [1.]
    var empty = List[Float64]()
    with assert_raises(contains="left update"):
        _ = SharedReduce[Left, Right].evaluate(singleton)
    with assert_raises(contains="left finish"):
        _ = SharedReduce[Left, Right].evaluate(empty)
    with assert_raises(contains="right update"):
        _ = SharedReduce[SumFold[], Right].evaluate(singleton)
    with assert_raises(contains="right finish"):
        _ = SharedReduce[SumFold[], Right].evaluate(empty)


@no_inline
def check_square_rounding(values: List[Float64]) raises:
    # Each square rounds before addition, including when the caller unrolls
    # the fold. Contracting either order can change the sum by two.
    var expected = Float64(18014398241046528)
    var total = SumFold[Square]()
    var mean = MeanFold[Square]()
    comptime for i in range(3):
        total.update(values[2 - i])
        mean.update(values[2 - i])
    assert_equal(total.finish(3), expected)
    assert_equal(mean.finish(3), expected / 3.)
    var mapped = SharedReduce[SumFold[], MeanFold[], Square].evaluate(values)
    var folded = SharedReduce[SumFold[Square], MeanFold[Square]].evaluate(values)
    assert_equal(mapped[0], expected)
    assert_equal(mapped[1], expected / 3.)
    assert_equal(folded[0], expected)
    assert_equal(folded[1], expected / 3.)


@no_inline
def check_custom(large: List[Float64]) raises:
    var custom = SharedReduce[_AddOne, _AddOne, Square].evaluate(large)
    assert_equal(custom[0], Float64(18014398241046528))
    assert_equal(custom[1], Float64(18014398241046528))


def main() raises:
    check_custom([134217727.])
    check_square_rounding([-0., 134217727., -1.])
    check_square_rounding([-0., -1., 134217727.])
    comptime Pair = SharedReduce[SumFold[Negate], MeanFold[Square], Add[1]]
    var values: List[Float64] = [1., -3., 5.]
    var pair = Pair.evaluate(values)
    assert_equal(pair[0], Sum[Map[Negate, Map[Add[1]]]].evaluate(values))
    assert_equal(pair[1], Mean[Map[Square, Map[Add[1]]]].evaluate(values))
    assert_equal(Pair.describe(), "shared_reduce(sum_fold(negate), mean_fold(square), add[1])")

    var subset = StridedView(values, 2, 2, -2)
    var on_view = SharedReduce[SumFold[], Last, Scale[2]].evaluate(subset)
    assert_equal(on_view[0], 12.)
    assert_equal(on_view[1], 10.)
    var empty = List[Float64]()
    var on_empty = SharedReduce[Last, SumFold[]].evaluate(empty)
    assert_equal(on_empty[0], -1.)
    assert_equal(on_empty[1], 0.)
    var empty_pair = Pair.evaluate(empty)
    assert_equal(empty_pair[0], 0.)
    assert_true(isnan(empty_pair[1]))
    var singleton: List[Float64] = [2.]
    var again = Pair.evaluate(singleton)
    assert_equal(again[0], -3.)
    assert_equal(again[1], 9.)
    var cancellation: List[Float64] = [1.0e16, -1.0e16, 1.0]
    var ordered = SharedReduce[SumFold[], MeanFold[]].evaluate(cancellation)
    assert_equal(ordered[0], 0.)
    assert_equal(ordered[1], 0.)
    var backward = StridedView(cancellation, 2, 3, -1)
    var reversed_pair = SharedReduce[SumFold[], MeanFold[]].evaluate(backward)
    assert_equal(reversed_pair[0], 1.0)
    assert_equal(reversed_pair[1], 1.0 / 3.0)
    var negative_zero: List[Float64] = [-0.0]
    var signed_pair = SharedReduce[SumFold[], MeanFold[]].evaluate(negative_zero)
    assert_equal(copysign(1.0, signed_pair[0]), -1.0)
    assert_equal(copysign(1.0, signed_pair[1]), -1.0)
    test_shared_transform()
    test_error_order()
    print("PASS shared reductions")
