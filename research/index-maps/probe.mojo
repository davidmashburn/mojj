"""The driver inserts assignment blocks expanded from the pinned trials."""
from mojj import Noun
from mojj._session import Session, evaluate
from inspector import inspect
from std.sys import argv
from std.testing import assert_equal, assert_raises


# PROGRAMS


def main() raises:
    var args = argv()
    if len(args) > 1:
        for j in range(1, len(args)):
            inspect(args[j])
        return
    for r in range(7):
        for c in range(7):
            var labels = List[Int]()
            for i in range(r):
                for j in range(c):
                    labels.append(10 * i + j + 1)
            var matrix = Noun(labels).with_shape([r, c])
            var flipped = flip(matrix)
            for result in [diag(matrix), flipped.copy(), swap(matrix), swap(flipped), signed(matrix)]:
                print(r, c, result.dims(), result.as_ints())
    for dims in [List[Int]([0, Int.MAX]), List[Int]([Int.MAX, 0])]:
        var empty = Noun(List[Int]()).with_shape(dims)
        assert_equal(diag(empty).dims(), List[Int]([0]))
        if dims[0] == 0:
            with assert_raises(contains="Int overflow in addition"):
                _ = eager(empty)
    print("extremes passed")
