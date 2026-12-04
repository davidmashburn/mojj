"""Queue-only correctness checks for ByteFrontier against a binary heap reference."""

from std.collections import List
from std.testing import assert_equal, assert_false, assert_raises, assert_true

from byte_frontier import ByteFrontier
from trial import QueueEntry, heap_push, heap_pop


struct RefFrontier(Movable):
    var capacity: Int
    var heap: List[QueueEntry]
    var order: Int
    var in_queue: List[Bool]

    def __init__(out self, capacity: Int):
        self.capacity = capacity
        self.heap = List[QueueEntry]()
        self.order = 0
        self.in_queue = List[Bool](length=capacity, fill=False)

    def has_items(self) -> Bool:
        return len(self.heap) > 0

    def push(mut self, site: Int, priority: UInt8) raises:
        if site < 0 or site >= self.capacity:
            raise Error("site out of range")
        if self.in_queue[site]:
            return
        self.in_queue[site] = True
        heap_push(self.heap, QueueEntry(priority, self.order, site))
        self.order += 1

    def pop(mut self) -> Int:
        var site = heap_pop(self.heap).pos
        self.in_queue[site] = False
        return site


def drain_both(mut fast: ByteFrontier, mut reference: RefFrontier) raises -> List[Int]:
    var got = List[Int]()
    while fast.has_items():
        assert_true(reference.has_items())
        var site = fast.pop()
        assert_equal(site, reference.pop())
        got.append(site)
    assert_false(reference.has_items())
    return got^


def test_empty_and_singleton() raises:
    var q = ByteFrontier(4)
    assert_false(q.has_items())
    with assert_raises():
        _ = q.pop()
    q.push(2, UInt8(7))
    assert_true(q.has_items())
    assert_equal(q.pop(), 2)
    assert_false(q.has_items())


def test_stable_ties_and_priority() raises:
    var n = 12
    var fast = ByteFrontier(n)
    var reference = RefFrontier(n)
    var priorities: List[UInt8] = [
        UInt8(8), UInt8(3), UInt8(3), UInt8(1), UInt8(8), UInt8(1), UInt8(3),
        UInt8(0), UInt8(0), UInt8(5), UInt8(5), UInt8(3),
    ]
    for site in range(n):
        fast.push(site, priorities[site])
        reference.push(site, priorities[site])
    var expected: List[Int] = [7, 8, 3, 5, 1, 2, 6, 11, 9, 10, 0, 4]
    assert_equal(drain_both(fast, reference), expected)


def test_mask_word_boundaries() raises:
    var n = 8
    var fast = ByteFrontier(n)
    var reference = RefFrontier(n)
    var levels: List[UInt8] = [
        UInt8(0), UInt8(63), UInt8(64), UInt8(127), UInt8(128), UInt8(191),
        UInt8(192), UInt8(255),
    ]
    for site in range(n):
        fast.push(site, levels[site])
        reference.push(site, levels[site])
    var boundary_expected: List[Int] = [0, 1, 2, 3, 4, 5, 6, 7]
    assert_equal(drain_both(fast, reference), boundary_expected)


def test_duplicate_push_ignored() raises:
    var fast = ByteFrontier(5)
    var reference = RefFrontier(5)
    fast.push(1, UInt8(2))
    reference.push(1, UInt8(2))
    fast.push(1, UInt8(0))
    reference.push(1, UInt8(0))
    fast.push(3, UInt8(2))
    reference.push(3, UInt8(2))
    var dup_expected: List[Int] = [1, 3]
    assert_equal(drain_both(fast, reference), dup_expected)


def test_adversarial_interleave() raises:
    var n = 20
    var fast = ByteFrontier(n)
    var reference = RefFrontier(n)
    var script_sites: List[Int] = [
        3, 1, 4, 1, 5, 9, 2, 6, 5, 3, 5, 8, 9, 7, 9, 3, 2, 3, 8, 4,
    ]
    var script_costs: List[UInt8] = [
        UInt8(4), UInt8(2), UInt8(7), UInt8(2), UInt8(9), UInt8(1), UInt8(3),
        UInt8(8), UInt8(9), UInt8(4), UInt8(9), UInt8(0), UInt8(1), UInt8(5),
        UInt8(1), UInt8(4), UInt8(3), UInt8(4), UInt8(0), UInt8(6),
    ]
    for i in range(len(script_sites)):
        var site = script_sites[i]
        fast.push(site, script_costs[i])
        reference.push(site, script_costs[i])
        if i % 3 == 1:
            assert_equal(fast.pop(), reference.pop())
    _ = drain_both(fast, reference)


def test_bounds_and_reentry() raises:
    with assert_raises():
        _ = ByteFrontier(-1)
    var fast = ByteFrontier(2)
    with assert_raises():
        fast.push(-1, 0)
    with assert_raises():
        fast.push(2, 0)
    fast.push(0, 255)
    fast.push(1, 64)
    assert_equal(fast.pop(), 1)
    fast.push(1, 0)
    assert_equal(fast.pop(), 1)
    assert_equal(fast.pop(), 0)


def main() raises:
    test_empty_and_singleton()
    test_stable_ties_and_priority()
    test_mask_word_boundaries()
    test_duplicate_push_ignored()
    test_adversarial_interleave()
    test_bounds_and_reentry()
    print("PASS test_frontier: 6 test groups")
