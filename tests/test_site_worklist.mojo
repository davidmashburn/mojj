"""Check the noun boundary and scheduling semantics of compiled worklists."""

from std.testing import assert_equal, assert_false, assert_raises, assert_true
from mojj import Noun
from mojj._site_worklist import SiteWorklist, frontier_choice


def test_order() raises:
    var waiting = Noun(List[Bool]([True, False]))
    var tied = Noun(List[Bool]([True, True]))
    assert_equal(frontier_choice[False](waiting, tied).as_int(), 1)
    with assert_raises():
        _ = frontier_choice[True](Noun(List[Int]([-1])), tied)

    var priorities = Noun(List[Int]([255, 64, 0, 64, 128, 192]))
    var queue = SiteWorklist(priorities)
    priorities.int_values[0] = 0
    assert_false(queue.has_items())
    queue.enqueue(Noun(List[Int]([0, 3, 3, 1, 4, 5, 2])))
    assert_true(queue.has_items())
    assert_equal(queue.pop(), 2)
    assert_equal(queue.pop(), 3)
    queue.enqueue(Noun(3))
    assert_equal(queue.pop(), 1)
    assert_equal(queue.pop(), 3)
    assert_equal(queue.pop(), 4)
    assert_equal(queue.pop(), 5)
    assert_equal(queue.pop(), 0)
    assert_false(queue.has_items())
    with assert_raises():
        _ = queue.pop()


def test_bool_and_empty_inputs() raises:
    var queue = SiteWorklist(Noun(List[Bool]([True, False])))
    queue.enqueue(Noun(List[Bool]([False, True, False])))
    assert_equal(queue.pop(), 1)
    queue.enqueue(Noun(True))
    assert_equal(queue.pop(), 1)
    assert_equal(queue.pop(), 0)
    assert_false(queue.has_items())

    var empty = SiteWorklist(Noun(List[Int]()))
    empty.enqueue(Noun(List[Int]()))
    assert_false(empty.has_items())
    with assert_raises():
        empty.enqueue(Noun(False))


def test_validation() raises:
    var matrix = Noun(List[Int]([1, 2])).with_shape([1, 2])
    var malformed = Noun(List[Bool]([False]))
    malformed.int_values.append(1)
    with assert_raises():
        _ = SiteWorklist(Noun(0))
    with assert_raises():
        _ = SiteWorklist(matrix)
    with assert_raises():
        _ = SiteWorklist(malformed)
    with assert_raises():
        _ = SiteWorklist(Noun(List[Float64]([1.0])))
    with assert_raises():
        _ = SiteWorklist(Noun(List[Int]([-1])))
    with assert_raises():
        _ = SiteWorklist(Noun(List[Int]([256])))

    var queue = SiteWorklist(Noun(List[Int]([0, 0, 0])))
    queue.enqueue(Noun(2))
    with assert_raises():
        queue.enqueue(Noun(List[Int]([0, 3])))
    with assert_raises():
        queue.enqueue(Noun(-1))
    with assert_raises():
        queue.enqueue(matrix)
    with assert_raises():
        queue.enqueue(malformed)
    with assert_raises():
        queue.enqueue(Noun(1.0))
    var invalid_scalar = Noun(1)
    invalid_scalar.int_values.append(0)
    with assert_raises():
        queue.enqueue(invalid_scalar)
    assert_equal(queue.pop(), 2)
    assert_false(queue.has_items())


def test_site_worklist() raises:
    test_order()
    test_bool_and_empty_inputs()
    test_validation()


def main() raises:
    test_site_worklist()
    print("PASS site worklist")
