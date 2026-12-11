"""Bound substitution of public mean / (+/ % #) by Mojj's numpy_mean.

Run: pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/mean-substitution.mojo
Literal expectations reuse sum.mojo's shape/dtype/value assertions; finite
Float64 values additionally require equal bits. NaNs are classified only.
"""
from std.collections import List
from std.math import isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

import mojj as jj
from mojj.nouns import NounDType
from mojj.verbs import Divide, Fork, Insert, Plus, Tally
from sum import check_float, check_shape


comptime Mean = Fork[Insert[Plus], Divide, Tally]


def exact(result: jj.Noun, dims: List[Int], values: List[Float64]) raises:
    check_float(result, dims, values)
    for i in range(len(values)):
        assert_equal(bitcast[DType.uint64](result.at(i).as_float()),
                     bitcast[DType.uint64](values[i]))


def nans(result: jj.Noun, dims: List[Int], count: Int) raises:
    check_shape(result, dims, NounDType.FLOAT64)
    assert_equal(result.length(), count)
    for i in range(count):
        assert_true(isnan(result.at(i).as_float()))


def fork_exact(y: jj.Noun, dims: List[Int], values: List[Float64]) raises:
    exact(jj.Expr["mean"].monad(y), dims, values)
    exact(jj.Expr["+/ % #"].monad(y), dims, values)
    exact(Mean.monad(y), dims, values)


def numpy_exact(
    y: jj.Noun, dims: List[Int], values: List[Float64],
    axis_dims: List[Int], axis_values: List[Float64],
) raises:
    exact(jj.numpy_mean(y), dims, values)
    exact(jj.Expr["numpy_mean"].monad(y), dims, values)
    exact(jj.numpy_mean(y, 0), axis_dims, axis_values)
    exact(jj.Expr["numpy_mean axis 0"].monad(y), axis_dims, axis_values)


def check_vector_and_matrix() raises:
    # The existing reference mean case; also a bounded agreement control.
    var y = jj.Noun(List[Float64]([1.0, 2.0, 3.0, 4.0]))
    fork_exact(y, [], [2.5])
    numpy_exact(y, [], [2.5], [], [2.5])
    # The leading-axis matrix example above: default all-atom mean differs.
    var matrix = jj.Noun(List[Float64]([0.0, 1.0, 2.0, 3.0, 4.0, 5.0])).with_shape([2, 3])
    fork_exact(matrix, [3], [1.5, 2.5, 3.5])
    numpy_exact(matrix, [], [2.5], [3], [1.5, 2.5, 3.5])
    print("Float64 [1,2,3,4]: all -> [] 2.5; [2,3] iota: fork/axis=0 -> [3] 1.5 2.5 3.5, default -> [] 2.5.")


def check_empty() raises:
    var empty = jj.Noun(List[Float64]())
    # Current Mojj IEEE 0/0, not the J zero in reference/results.json.
    nans(jj.Expr["mean"].monad(empty), [], 1)
    nans(jj.Expr["+/ % #"].monad(empty), [], 1)
    nans(Mean.monad(empty), [], 1)
    nans(jj.numpy_mean(empty), [], 1)
    nans(jj.Expr["numpy_mean"].monad(empty), [], 1)
    nans(jj.numpy_mean(empty, 0), [], 1)
    nans(jj.Expr["numpy_mean axis 0"].monad(empty), [], 1)

    var no_rows = empty.with_shape([0, 3])
    nans(jj.Expr["mean"].monad(no_rows), [3], 3)
    nans(jj.Expr["+/ % #"].monad(no_rows), [3], 3)
    nans(Mean.monad(no_rows), [3], 3)
    nans(jj.numpy_mean(no_rows), [], 1)
    nans(jj.Expr["numpy_mean"].monad(no_rows), [], 1)
    nans(jj.numpy_mean(no_rows, 0), [3], 3)
    nans(jj.Expr["numpy_mean axis 0"].monad(no_rows), [3], 3)

    var no_columns = empty.with_shape([2, 0])
    fork_exact(no_columns, [0], [])
    nans(jj.numpy_mean(no_columns), [], 1)
    nans(jj.Expr["numpy_mean"].monad(no_columns), [], 1)
    exact(jj.numpy_mean(no_columns, 0), [0], [])
    exact(jj.Expr["numpy_mean axis 0"].monad(no_columns), [0], [])
    print("Empty Float64: [0] all -> [] NaN; [0,3] fork/axis=0 -> [3] NaNs, default -> [] NaN; [2,0] fork/axis=0 -> [0] empty, default -> [] NaN.")


def check_rounding() raises:
    # Reuse sum.mojo's three-atom cancellation: right fold vs forward sum.
    # These two exact expected bit patterns alone refute both substitutions.
    var third = bitcast[DType.float64](UInt64(0x3FD5555555555555))
    var cancellation = jj.Noun(List[Float64]([1.0, 1e16, -1e16]))
    fork_exact(cancellation, [], [third])
    numpy_exact(cancellation, [], [0.0], [], [0.0])
    # The same atoms in a matrix exercise leading-axis cells, not vector sum.
    var column = cancellation.with_shape([3, 1])
    fork_exact(column, [1], [third])
    numpy_exact(column, [], [0.0], [1], [0.0])
    var reversed = jj.Noun(List[Float64]([-1e16, 1e16, 1.0]))
    fork_exact(reversed, [], [0.0])
    numpy_exact(reversed, [], [third], [], [third])
    var negative_zero = jj.Noun(List[Float64]([-0.0]))
    fork_exact(negative_zero, [], [-0.0])
    numpy_exact(negative_zero, [], [0.0], [], [0.0])
    print("Cancellation [1,1e16,-1e16]: fork -> 0x3fd5555555555555, both numpy candidates -> 0x0000000000000000; reversed vector swaps these; [3,1] also differs.")
    print("Float64 [-0.0]: fork -> 0x8000000000000000, both numpy candidates -> 0x0000000000000000.")


def reject_numpy_nonfloat(y: jj.Noun) raises:
    with assert_raises(contains="require Float64"):
        _ = jj.numpy_mean(y)
    with assert_raises(contains="require Float64"):
        _ = jj.Expr["numpy_mean"].monad(y)
    with assert_raises(contains="require Float64"):
        _ = jj.numpy_mean(y, 0)
    with assert_raises(contains="require Float64"):
        _ = jj.Expr["numpy_mean axis 0"].monad(y)


def check_domain() raises:
    var ints = jj.Noun(List[Int]([1, 2, 3, 4]))
    fork_exact(ints, [], [2.5])
    reject_numpy_nonfloat(ints)
    var bools = jj.Noun(List[Bool]([True, False, True]))
    fork_exact(bools, [], [bitcast[DType.float64](UInt64(0x3FE5555555555555))])
    reject_numpy_nonfloat(bools)
    # Without a selected axis numpy_mean accepts a Float64 scalar, but axis=0
    # rejects it. The fork treats it as one item; also preserve its zero sign.
    var scalar = jj.Noun(Float64(-0.0))
    fork_exact(scalar, [], [-0.0])
    exact(jj.numpy_mean(scalar), [], [0.0])
    exact(jj.Expr["numpy_mean"].monad(scalar), [], [0.0])
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_mean(scalar, 0)
    with assert_raises(contains="axis out of range"):
        _ = jj.Expr["numpy_mean axis 0"].monad(scalar)
    print("Int [1,2,3,4]/Bool [true,false,true]: fork -> Float64 2.5/2/3; both numpy candidates reject (require Float64).")
    print("Float64 scalar -0.0: fork -> -0.0, numpy default -> +0.0, numpy axis=0 rejects (axis out of range).")


def main() raises:
    check_vector_and_matrix()
    check_empty()
    check_rounding()
    check_domain()
    print("Verified public mean, explicit fork, typed fork, numpy_mean and axis=0: rank/shape/dtype, finite bits, NaN classification and rejection outcomes.")
