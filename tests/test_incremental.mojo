"""Materialized revisions compared to the public batch expression."""
from std.math import inf, isnan, nan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true
from mojj.incremental import MAX_COUNT, MAX_MAGNITUDE, SquareMean
from mojj.strings import Expr


comptime Batch = Expr["mean of square"]


def check(state: SquareMean, values: List[Float64], expected: Int64) raises:
    assert_equal(state.count, len(values))
    assert_true(state.exact)
    assert_equal(state.sum_squares, expected)
    var batch = Batch.reduce(values)
    if len(values) == 0:
        assert_true(isnan(batch) and isnan(state.value))
    else:
        assert_equal(state.value, batch)


def main() raises:
    assert_equal(Batch.describe(), Expr["(+/ % #) @: *:"].describe())
    var state = SquareMean()
    var values: List[Float64] = [1, 2, 3, 4, 5]
    _ = state.update(0, values)
    check(state, values, 55)
    assert_equal(state.value, 11.0)
    assert_equal(state.describe(), Batch.describe() + " (exact integer accumulator)")
    values[2] = 7
    assert_equal(state.update_changed(0, 1, values, [2]), 19.0)
    check(state, values, 95)
    assert_equal(state.update_changed(0, 1, values, [2]), 19.0)
    check(state, values, 95)
    _ = values.pop(2)
    assert_equal(state.update(2, values), 11.5)
    check(state, values, 46)
    values.insert(2, 3)
    assert_equal(state.update(3, values), 11.0)
    check(state, values, 55)
    assert_equal(state.rebuilds, 1)
    test_revisions()
    test_limits()
    test_floats()
    test_trace()
    print("incremental mean of square passed")


def test_revisions() raises:
    var state = SquareMean(dataset_version=37)
    var values: List[Float64] = [-3, 3, -3]
    _ = state.update(12, values)
    var snapshot = state.result()
    assert_equal(snapshot.dataset_version, 37)
    assert_equal(snapshot.revision, 12)
    assert_equal(snapshot.value, 9.0)
    assert_equal(type_of(snapshot).evaluator_version, 1)
    check(state, values, 27)
    _ = state.update(13, values)
    check(state, values, 27)
    # Two concurrent replacements arrive in one materialization.
    values = [-5, 3, 6]
    _ = state.update_changed(13, 14, values, [0, 2])
    check(state, values, 70)
    assert_equal(state.rebuilds, 1)
    _ = state.update(17, [2, 2])
    _ = state.update(16, [-1])
    _ = state.update(17, [2, 2])
    check(state, [2, 2], 8)
    assert_equal(state.revision, 17)
    assert_equal(state.rebuilds, 2)
    _ = state.update_changed(14, 18, [1, 2], [0])
    check(state, [1, 2], 5)
    assert_equal(state.rebuilds, 3)
    _ = state.update_changed(18, 19, [3, 4], [0, 0])
    _ = state.update_changed(19, 20, [4, 3], [1, 0])
    _ = state.update_changed(20, 21, [4, 3], [-1])
    _ = state.update_changed(21, 22, [4, 3], [2])
    _ = state.update_changed(22, 23, [4, 3, 3], [2])
    check(state, [4, 3, 3], 34)
    assert_equal(state.rebuilds, 8)
    _ = state.update(24, [])
    check(state, [], 0)
    _ = state.update(25, [-1])
    check(state, [-1], 1)
    with assert_raises():
        _ = state.update(-1, [])
    check(state, [-1], 1)
    var restart = SquareMean()
    _ = restart.update_changed(24, 25, [-1], [])
    check(restart, [-1], 1)
    assert_equal(restart.rebuilds, 1)


def test_limits() raises:
    var state = SquareMean()
    var limit = Float64(MAX_MAGNITUDE)
    var values = List[Float64](length=MAX_COUNT, fill=limit)
    _ = state.update(0, values)
    check(state, values, Int64(1) << 53)
    values[0] = -limit
    _ = state.update_changed(0, 1, values, [0])
    check(state, values, Int64(1) << 53)
    values.append(limit)
    assert_equal(state.update(2, values), Batch.reduce(values))
    assert_true(not state.exact)
    assert_equal(state.describe(), Batch.describe() + " (batch, length exceeds 2097152)")
    for x in List[Float64]([limit + 1, -limit - 1, 1.0e300]):
        var outside: List[Float64] = [x]
        assert_equal(state.update(state.revision + 1, outside), Batch.reduce(outside))
        assert_true(not state.exact)


def test_floats() raises:
    var state = SquareMean()
    _ = state.update(0, [-0.0])
    check(state, [0.0], 0)
    assert_equal(bitcast[DType.uint64](state.value), UInt64(0))
    var infinity = inf[DType.float64]()
    for x in List[Float64]([0.1, infinity, -infinity, nan[DType.float64]()]):
        var values: List[Float64] = [1, x]
        _ = state.update(state.revision + 1, [2, 3])
        _ = state.update_changed(state.revision, state.revision + 1, values, [0, 1])
        var batch = Batch.reduce(values)
        assert_true(not state.exact)
        assert_true(state.value == batch or (isnan(batch) and isnan(state.value)))
    # Removing a huge square would cancel small contributions in a rolling
    # floating accumulator. Reorder and repeat without carrying any drift.
    for i in range(128):
        var values: List[Float64] = [0.1, 1.0e16, 1.0]
        if i % 2:
            values = [1.0, 0.1, 1.0e16]
        _ = state.update(state.revision + 1, values)
        assert_equal(state.value, Batch.reduce(values))
        _ = state.update(state.revision + 1, [1, 2])
        check(state, [1, 2], 5)


def test_trace() raises:
    comptime seed = 1221
    var r = Int(seed)
    var state = SquareMean()
    var values = List[Float64](length=37, fill=0.0)
    _ = state.update(0, values)
    for revision in range(1, 1001):
        r = (r * 48271) % 2147483647
        var index = r % len(values)
        var old = values[index]
        values[index] = Float64(r % 1001 - 500)
        if revision % 2:
            _ = state.update_changed(revision - 1, revision, values, [index])
        else:
            _ = state.update(revision, values)
        var expected = Int64(0)
        for x in values:
            expected += Int64(x) * Int64(x)
        try:
            check(state, values, expected)
            assert_equal(state.revision, revision)
        except e:
            print("mean of square seed", seed, "revision", revision, "index", index,
                  "old", old, "new", values[index], "input", values)
            raise e^
