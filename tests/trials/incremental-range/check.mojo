"""Compare every published revision with an independent linear search."""
from std.testing import assert_equal, assert_true, assert_raises
from blocks import BlockRange, Completion


def check(answer: Completion, revision: Int, values: List[Int]) raises:
    assert_true(answer.matches(dataset_version=4, revision=revision, formula_version=6))
    assert_equal(answer.count, len(values))
    if len(values) == 0:
        assert_true(answer.bounds.low > answer.bounds.high)
        return
    var low = values[0]
    var high = values[0]
    for value in values:
        if value < low:
            low = value
        if value > high:
            high = value
    assert_equal(answer.bounds.low, low)
    assert_equal(answer.bounds.high, high)


def transitions[width: Int]() raises:
    var state = BlockRange[width](dataset_version=4, formula_version=6)
    assert_true(not state.result.matches(dataset_version=4, revision=-1, formula_version=6))
    var values: List[Int] = [Int.MIN, Int.MAX, 0, 3, Int.MAX, Int.MIN, -1]
    var saved = state.update_changed(-1, 0, values, [])
    check(saved, 0, values)
    assert_equal(state.rebuilds, 1)
    values[0] = -2
    values[1] = 2
    check(state.update_changed(0, 1, values, [0, 1]), 1, values)
    values[4] = 4
    values[5] = -4
    check(state.update_changed(1, 2, values, [4, 5]), 2, values)
    assert_equal(state.rebuilds, 1)
    assert_equal(saved.bounds.low, Int.MIN)
    assert_equal(saved.bounds.high, Int.MAX)
    assert_true(not saved.matches(dataset_version=4, revision=2, formula_version=6))
    assert_true(not saved.matches(dataset_version=4, revision=0, formula_version=7))
    assert_true(not saved.matches(dataset_version=5, revision=0, formula_version=6))
    check(state.update(2, []), 2, values)
    check(state.update_changed(0, 1, [], []), 2, values)
    with assert_raises():
        _ = state.update_changed(2, -1, [], [])
    with assert_raises():
        _ = state.update(-1, [])
    check(state.result, 2, values)
    check(state.update_changed(2, 3, values, []), 3, values)
    assert_equal(state.rebuilds, 1)
    var invalid: List[List[Int]] = [[-1], [0, 7], [1, 1], [3, 2]]
    for bad in invalid:
        var base = state.result.revision
        values[6] = base + 100
        check(state.update_changed(base, base + 1, values, bad), base + 1, values)
    assert_equal(state.rebuilds, 5)
    values[0] = Int.MIN
    check(state.update_changed(1, 8, values, []), 8, values)
    values[0] = Int.MAX
    check(state.update_changed(8, 10, values, []), 10, values)
    values.append(-100)
    check(state.update_changed(10, 11, values, [7]), 11, values)
    check(state.update_changed(11, 12, [], []), 12, [])
    check(state.update_changed(12, 13, [], []), 13, [])
    assert_equal(state.rebuilds, 9)
    check(state.update_changed(13, 14, [Int.MIN], []), 14, [Int.MIN])
    check(state.update_changed(14, 15, [Int.MAX], [0]), 15, [Int.MAX])


def event_controls[width: Int]() raises:
    var state = BlockRange[width](dataset_version=4, formula_version=6)
    var before: List[Int] = [Int.MIN, Int.MAX, Int.MIN, 8]
    var after: List[Int] = [1, -3, 1, 8]
    check(state.update_touched(-1, 0, before, []), 0, before)
    check(state.update_touched(0, 1, after, [2, 1, 2, 0, 0, 1, 3]), 1, after)
    check(state.update_touched(0, 1, [], [-1]), 1, after)
    check(state.update_between(1, 2, after, before), 2, before)
    check(state.update_between(0, 0, [], []), 2, before)
    assert_equal(state.rebuilds, 1)
    check(state.update_touched(2, 3, after, [0, 4]), 3, after)
    check(state.update_touched(3, 4, before, [2, -1]), 4, before)
    check(state.update_between(4, 5, [], after), 5, after)
    check(state.update_between(5, 7, after, before), 7, before)
    check(state.update_touched(5, 8, after, []), 8, after)
    check(state.update_between(8, 9, after, []), 9, [])
    check(state.update_between(9, 10, [], []), 10, [])
    check(state.update_touched(10, 11, [], []), 11, [])
    assert_equal(state.rebuilds, 7)
    with assert_raises(contains="negative input revision"):
        _ = state.update_touched(11, -1, before, [])
    with assert_raises(contains="negative input revision"):
        _ = state.update_between(11, -1, [], before)
    check(state.result, 11, [])


def traces[width: Int]() raises:
    var state = BlockRange[width](dataset_version=4, formula_version=6)
    var touched = BlockRange[width](dataset_version=4, formula_version=6)
    var compared = BlockRange[width](dataset_version=4, formula_version=6)
    var revision = 0
    for n in List[Int]([1, 2, 7, 63, 64, 65, 255, 256, 257, 4099]):
        var values = List[Int](length=n, fill=0)
        check(state.update(revision, values), revision, values)
        check(touched.update(revision, values), revision, values)
        check(compared.update(revision, values), revision, values)
        for step in range(128):
            var before = values.copy()
            var indices = List[Int]()
            var stride = 1 + (step * 19) % (n + 1)
            for i in range(step % stride, n, stride):
                indices.append(i)
                values[i] = ((i + step * 43) % 203) - 101
            revision += 1
            check(state.update_changed(revision - 1, revision, values, indices), revision, values)
            var events = List[Int]()
            for j in range(len(indices) - 1, -1, -1):
                events.append(indices[j])
                if j % 3 == 0:
                    events.append(indices[j])
            check(touched.update_touched(revision - 1, revision, values, events), revision, values)
            check(compared.update_between(revision - 1, revision, before, values), revision, values)
        revision += 1
    assert_equal(state.rebuilds, 10)
    assert_equal(touched.rebuilds, 10)
    assert_equal(compared.rebuilds, 10)


def verify[width: Int]() raises:
    transitions[width]()
    event_controls[width]()
    traces[width]()


def main() raises:
    verify[1]()
    verify[7]()
    verify[64]()
    verify[256]()
    verify[1024]()
    print("Five widths, stale and malformed revisions, 6400 updates per method passed")
