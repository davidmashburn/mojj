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
    assert_equal(Batch.describe(), "compose_all(fork(insert(+), %, #), square)")
    comptime Symbolic = Expr["(+/ % #) @: *:"]
    assert_equal(Symbolic.describe(), "compose_all(fork(insert(+), %, #), *:)")
    var state = SquareMean()
    var values: List[Float64] = [1, 2, 3, 4, 5]
    assert_equal(Symbolic.reduce(values), Batch.reduce(values))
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
    test_completions()
    test_revisions()
    test_limits()
    test_touched()
    test_floats()
    test_trace()
    test_snapshot_pairs()
    print("incremental mean of square passed")


def test_completions() raises:
    var first = SquareMean(dataset_version=7, formula_version=1)
    assert_true(not first.result().matches(dataset_version=7, revision=-1, formula_version=1))
    _ = first.update(3, [1, 2])
    var old = first.result()
    assert_true(old.matches(dataset_version=7, revision=3, formula_version=1))
    _ = first.update(4, [1, 3])
    assert_true(not old.matches(dataset_version=7, revision=4, formula_version=1))
    assert_true(not old.matches(dataset_version=8, revision=3, formula_version=1))
    # Returning to this formula after an edit can reuse the very same vector.
    var again = SquareMean(dataset_version=7, formula_version=3)
    _ = again.update(3, [1, 2])
    assert_equal(again.result().value, old.value)
    assert_true(not old.matches(dataset_version=7, revision=3, formula_version=3))
    assert_true(again.result().matches(dataset_version=7, revision=3, formula_version=3))
    _ = again.update(4, [1.5, 2])
    assert_true(not again.exact)
    assert_true(again.result().matches(dataset_version=7, revision=4, formula_version=3))


def test_revisions() raises:
    var state = SquareMean(dataset_version=37)
    var values: List[Float64] = [-3, 3, -3]
    _ = state.update(12, values)
    var snapshot = state.result()
    assert_equal(snapshot.dataset_version, 37)
    assert_equal(snapshot.formula_version, 0)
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
    check(state, [2, 2], 8)
    assert_equal(state.update(16, [-1]), 4.0)
    assert_equal(state.update_changed(15, 16, [99], [0]), 4.0)
    assert_equal(state.update(17, [2, 2]), 4.0)
    check(state, [2, 2], 8)
    assert_equal(state.revision, 17)
    assert_equal(state.rebuilds, 2)
    _ = state.update_changed(14, 18, [1, 2], [0])
    check(state, [1, 2], 5)
    assert_equal(state.rebuilds, 3)
    # A later rebuild must not mask a wrong answer on a malformed hint.
    check_rebuild(state, [3, 4], [0, 0], 25)
    check_rebuild(state, [4, 3], [1, 0], 25)
    check_rebuild(state, [1, 3], [-1], 10)
    check_rebuild(state, [4, 3], [0, 2], 25)
    check_rebuild(state, [4, 3, 3], [2], 34)
    _ = state.update(24, [])
    check(state, [], 0)
    _ = state.update(25, [-1])
    check(state, [-1], 1)
    with assert_raises():
        _ = state.update(-1, [])
    with assert_raises():
        _ = state.update_changed(25, -1, [], [])
    check(state, [-1], 1)
    assert_equal(state.revision, 25)
    assert_equal(snapshot.revision, 12)
    assert_equal(snapshot.value, 9.0)
    var restart = SquareMean()
    _ = restart.update_changed(24, 25, [-1], [])
    check(restart, [-1], 1)
    assert_equal(restart.rebuilds, 1)


def check_rebuild(
    mut state: SquareMean, values: List[Float64], indices: List[Int], expected: Int64
) raises:
    var base = state.revision
    var rebuilds = state.rebuilds
    var answer = state.update_changed(base, base + 1, values, indices)
    check(state, values, expected)
    assert_equal(answer, state.value)
    assert_equal(state.revision, base + 1)
    assert_equal(state.rebuilds, rebuilds + 1)


def test_touched() raises:
    # Exhaust every edit log of length zero through five over three slots.
    # Repeated writes may restore the original value.
    var logs = 1
    for length in range(6):
        for code in range(logs):
            var state = SquareMean()
            var values: List[Float64] = [3, 5, -8]
            _ = state.update(0, values)
            var edits = List[Int](capacity=length)
            var digits = code
            for j in range(length):
                var i = digits % 3
                digits //= 3
                edits.append(i)
                values[i] = 1 - values[i]
            var expected = Int64(0)
            for value in values:
                expected += Int64(value * value)
            _ = state.update_touched(0, 1, values, edits)
            check(state, values, expected)
            assert_equal(state._previous, values)
            _ = state.update_changed(1, 2, [1, 2, 3], [0, 1, 2])
            check(state, [1, 2, 3], 14)
            assert_equal(state.rebuilds, 1)
        logs *= 3

    var state = SquareMean()
    _ = state.update_touched(0, 1, [1, 2], [1, 0, 1])
    check(state, [1, 2], 5)
    _ = state.update_touched(1, 2, [4, 3], [1, 1, -1])
    check(state, [4, 3], 25)
    _ = state.update_touched(2, 3, [7, 8], [1, 2])
    check(state, [7, 8], 113)
    _ = state.update_touched(1, 4, [2, 1], [])
    check(state, [2, 1], 5)
    _ = state.update_touched(4, 6, [2, 4], [])
    check(state, [2, 4], 20)
    _ = state.update_touched(6, 7, [2, 4, 1], [])
    check(state, [2, 4, 1], 21)
    assert_equal(state.rebuilds, 6)
    _ = state.update_touched(6, 7, [9], [0])
    _ = state.update_touched(4, 5, [9], [0])
    check(state, [2, 4, 1], 21)
    with assert_raises():
        _ = state.update_touched(7, -1, [], [])
    _ = state.update_touched(7, 8, [4, 0.5, 3], [2, 0, 2, 1])
    assert_true(not state.exact)
    assert_equal(state.value, Batch.reduce([4, 0.5, 3]))
    _ = state.update_touched(8, 9, [4, 0, 3], [1, 1])
    check(state, [4, 0, 3], 25)


def test_limits() raises:
    var state = SquareMean()
    var limit = Float64(MAX_MAGNITUDE)
    var values = List[Float64](length=MAX_COUNT, fill=limit)
    _ = state.update(0, values)
    check(state, values, Int64(1) << 53)
    values[0] = -limit
    _ = state.update_changed(0, 1, values, [0])
    check(state, values, Int64(1) << 53)
    values[MAX_COUNT - 1] = 0
    _ = state.update_touched(1, 2, values, [MAX_COUNT - 1, 0, MAX_COUNT - 1])
    check(state, values, (Int64(1) << 53) - (Int64(1) << 32))
    values[MAX_COUNT - 1] = limit
    _ = state.update_touched(2, 3, values, [MAX_COUNT - 1, MAX_COUNT - 1])
    check(state, values, Int64(1) << 53)
    values.append(limit)
    assert_equal(state.update(4, values), Batch.reduce(values))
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
    # At 2^54, the right fold rounds three unit additions differently
    # from adding their sum once. Both snapshots require the batch path.
    var first: List[Float64] = [134217728, 1, 1, 1]
    var last: List[Float64] = [1, 1, 1, 134217728]
    assert_true(Batch.reduce(first) != Batch.reduce(last))
    for i in range(128):
        ref values = first if i % 2 else last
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
        var expected = Int64(0)
        for x in values:
            expected += Int64(x) * Int64(x)
        try:
            if revision % 2:
                _ = state.update_changed(revision - 1, revision, values, [index])
            else:
                _ = state.update(revision, values)
            check(state, values, expected)
            assert_equal(state.revision, revision)
        except e:
            print("mean of square seed", seed, "revision", revision, "index", index,
                  "old", old, "new", values[index], "input", values)
            raise e^


def check_small(state: SquareMean, revision: Int, values: List[Float64]) raises:
    assert_equal(state.revision, revision)
    var expected = Int64(0)
    for x in values:
        if x == 0.5:
            assert_equal(state.count, len(values))
            assert_true(not state.exact)
            assert_equal(state.value, Batch.reduce(values))
            return
        expected += Int64(x) * Int64(x)
    check(state, values, expected)


def test_snapshot_pairs() raises:
    # Every vector of length 0..3 over this alphabet, including duplicates,
    # permutations and a fractional value that must invalidate exact state.
    var vectors = List[List[Float64]]()
    vectors.append(List[Float64]())
    var alphabet: List[Float64] = [-1, 0, 2, 0.5]
    var first = 0
    for _ in range(3):
        var end = len(vectors)
        for i in range(first, end):
            for x in alphabet:
                var next = vectors[i].copy()
                next.append(x)
                vectors.append(next^)
        first = end
    assert_equal(len(vectors), 85)
    for before in vectors:
        for after in vectors:
            var state = SquareMean()
            try:
                _ = state.update(0, before)
                check_small(state, 0, before)
                _ = state.update(1, after)
                check_small(state, 1, after)
                # A permutation can preserve the total but corrupt the next
                # positional update. Replace one slot at a time to expose it.
                var probe = after.copy()
                for i in range(len(probe)):
                    probe[i] = 1.0
                    _ = state.update_changed(i + 1, i + 2, probe, [i])
                    check_small(state, i + 2, probe)
            except e:
                print("mean of square revision", state.revision, "before", before,
                      "after", after, "then replace each slot with 1 in order")
                raise e^
