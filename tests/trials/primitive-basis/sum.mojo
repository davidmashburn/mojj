"""Native Insert[Plus] leading-axis/rank witnesses, not an all-axis sum model.

Run: pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/sum.mojo
Expected shapes, dtypes and atoms are literals independent of the operation.
"""
from std.collections import List
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Noun
from mojj.array_modifiers import rank_monad
from mojj.nouns import NounDType
from mojj.verbs import Insert, Plus


def check_shape(result: Noun, dims: List[Int], dtype: NounDType) raises:
    assert_equal(result.rank, len(dims))
    assert_equal(result.dims(), dims)
    assert_true(result.dtype == dtype)


def check_int(result: Noun, dims: List[Int], values: List[Int]) raises:
    check_shape(result, dims, NounDType.INT)
    assert_equal(result.length(), len(values))
    for i in range(len(values)):
        assert_equal(result.at(i).as_int(), values[i])


def check_float(result: Noun, dims: List[Int], values: List[Float64]) raises:
    check_shape(result, dims, NounDType.FLOAT64)
    assert_equal(result.length(), len(values))
    for i in range(len(values)):
        assert_equal(result.at(i).as_float(), values[i])


def int_layout(dims: List[Int], out_dims: List[Int], sums: List[Int]) raises:
    var source = Noun(List[Int]([1, 2, 3, 4, 5, 6])).with_shape(dims)
    check_int(Plus.dyad(source, source), dims, [2, 4, 6, 8, 10, 12])
    check_int(Plus.dyad(Noun(1), source), dims, [2, 3, 4, 5, 6, 7])
    var reduced = Insert[Plus].monad(source)
    check_int(reduced, out_dims, sums)
    assert_true(not source.same_shape(reduced))


def float_layout(dims: List[Int], out_dims: List[Int], sums: List[Float64]) raises:
    var source = Noun(List[Float64]([0.5, -1.0, 2.0, 0.0])).with_shape(dims)
    check_float(Plus.dyad(source, source), dims, [1.0, -2.0, 4.0, 0.0])
    check_float(Plus.dyad(source, Noun(1.0)), dims, [1.5, 0.0, 3.0, 1.0])
    var reduced = Insert[Plus].monad(source)
    check_float(reduced, out_dims, sums)
    assert_true(not source.same_shape(reduced))


def check_layouts() raises:
    # Exactly the seven input layouts/ravels of shape.mojo. In higher ranks
    # Corollary B applies; only the vectors are instances of Corollary A.
    int_layout([6], [], [21])
    int_layout([2, 3], [3], [5, 7, 9])
    int_layout([3, 2], [2], [9, 12])
    int_layout([1, 1, 6], [1, 6], [1, 2, 3, 4, 5, 6])
    float_layout([4], [], [1.5])
    float_layout([2, 2], [2], [2.5, -1.0])
    float_layout([1, 2, 2], [2, 2], [0.5, -1.0, 2.0, 0.0])

    var matrix = Noun(List[Int]([1, 2, 3, 4, 5, 6])).with_shape([2, 3])
    check_int(rank_monad[Insert[Plus]](matrix, 1), [2], [6, 15])
    # Scalar extension above and leading-prefix agreement here are maps, not folds.
    check_int(Plus.dyad(Noun(List[Int]([10, 20])), matrix), [2, 3], [11, 12, 13, 24, 25, 26])
    with assert_raises(contains="shape agreement failed"):
        _ = Plus.dyad(matrix, Noun(List[Int]([10, 20, 30])))


def check_empty_and_scalar() raises:
    check_int(Insert[Plus].monad(Noun(7)), [], [7])
    check_float(Insert[Plus].monad(Noun(-2.5)), [], [-2.5])
    check_int(Insert[Plus].monad(Noun(List[Int]([7]))), [], [7])
    check_float(Insert[Plus].monad(Noun(List[Float64]([-2.5]))), [], [-2.5])

    check_int(Insert[Plus].monad(Noun(List[Int]())), [], [0])
    check_int(Insert[Plus].monad(Noun(List[Int]()).with_shape([0, 3])), [3], [0, 0, 0])
    check_int(Insert[Plus].monad(Noun(List[Int]()).with_shape([2, 0])), [0], [])
    check_int(Insert[Plus].monad(Noun(List[Int]()).with_shape([0, 0])), [0], [])
    check_int(Insert[Plus].monad(Noun(List[Int]()).with_shape([0, 2, 3])), [2, 3], [0, 0, 0, 0, 0, 0])
    check_int(Insert[Plus].monad(Noun(List[Int]()).with_shape([2, 0, 3])), [0, 3], [])
    check_float(Insert[Plus].monad(Noun(List[Float64]())), [], [0.0])
    check_float(Insert[Plus].monad(Noun(List[Float64]()).with_shape([0, 3])), [3], [0.0, 0.0, 0.0])
    check_float(Insert[Plus].monad(Noun(List[Float64]()).with_shape([2, 0])), [0], [])
    check_float(Insert[Plus].monad(Noun(List[Float64]()).with_shape([0, 0])), [0], [])

    # Bool addition promotes to Int, but no dyad runs on a singleton/scalar.
    check_int(Insert[Plus].monad(Noun(List[Bool]([True, False, True]))), [], [2])
    check_int(Insert[Plus].monad(Noun(List[Bool]())), [], [0])
    check_int(Insert[Plus].monad(Noun(List[Bool]()).with_shape([0, 2])), [2], [0, 0])
    check_int(Insert[Plus].monad(Noun(List[Bool]()).with_shape([2, 0])), [0], [])
    var one_empty_row = Insert[Plus].monad(Noun(List[Bool]()).with_shape([1, 0]))
    check_shape(one_empty_row, [0], NounDType.BOOL)
    assert_equal(one_empty_row.length(), 0)
    var scalar = Insert[Plus].monad(Noun(True))
    check_shape(scalar, [], NounDType.BOOL)
    assert_equal(scalar.as_bool(), True)
    var singleton = Insert[Plus].monad(Noun(List[Bool]([True])))
    check_shape(singleton, [], NounDType.BOOL)
    assert_equal(singleton.as_bool(), True)


def check_order_and_projections() raises:
    # Fixed n=3: licensed at(i) projections permit a scalar tree at depth 2.
    # Repeating the first atom matches [1,1,1], but fails this signed control.
    check_int(Insert[Plus].monad(Noun(List[Int]([1, 1, 1]))), [], [3])
    var signed = Noun(List[Int]([3, -1, 4]))
    check_int(Insert[Plus].monad(signed), [], [6])
    check_int(Plus.dyad(signed.at(0), Plus.dyad(signed.at(1), signed.at(2))), [], [6])
    check_int(Plus.dyad(Plus.dyad(signed.at(0), signed.at(0)), signed.at(0)), [], [9])

    # Exact-integer coefficient equivalence cannot merge these native trees:
    # the right fold overflows, although a left grouping succeeds (and vice versa).
    var right_overflow = Noun(List[Int]([Int.MIN, Int.MAX, 1]))
    with assert_raises(contains="Int overflow in addition"):
        _ = Insert[Plus].monad(right_overflow)
    check_int(Plus.dyad(Plus.dyad(right_overflow.at(0), right_overflow.at(1)), right_overflow.at(2)), [], [0])
    var left_overflow = Noun(List[Int]([Int.MAX, 1, -1]))
    check_int(Insert[Plus].monad(left_overflow), [], [Int.MAX])
    with assert_raises(contains="Int overflow in addition"):
        _ = Plus.dyad(Plus.dyad(left_overflow.at(0), left_overflow.at(1)), left_overflow.at(2))

    # Float64 order control: native strict right fold = 1, left grouping = 0.
    var roundoff = Noun(List[Float64]([1.0, 1e16, -1e16]))
    check_float(Insert[Plus].monad(roundoff), [], [1.0])
    check_float(Insert[Plus].monad(roundoff.with_shape([3, 1])), [1], [1.0])
    check_float(Plus.dyad(Plus.dyad(roundoff.at(0), roundoff.at(1)), roundoff.at(2)), [], [0.0])
    # Four atoms additionally discriminate the balanced tree and axis grouping.
    var cancel = Noun(List[Float64]([1.0, 1e16, -1e16, 1.0]))
    check_float(Insert[Plus].monad(cancel), [], [1.0])
    check_float(Plus.dyad(Plus.dyad(cancel.at(0), cancel.at(1)), Plus.dyad(cancel.at(2), cancel.at(3))), [], [0.0])
    # Same ravel, different leading grouping; never label either an all-axis +/.
    check_float(Insert[Plus].monad(cancel.with_shape([2, 2])), [2], [-1e16, 1e16])
    check_float(Insert[Plus].monad(Insert[Plus].monad(cancel.with_shape([2, 2]))), [], [0.0])


def main() raises:
    check_layouts()
    check_empty_and_scalar()
    check_order_and_projections()
    print("Verified native +/ on all seven shape.mojo layouts; independent rank/dtype/atom expectations.")
    print("Verified rank control, agreement, empty axes, Bool promotion, checked Int overflow and Float64 order.")
