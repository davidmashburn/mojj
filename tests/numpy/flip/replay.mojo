"""Owned axis flips leave the input storage unchanged."""

from std.testing import assert_equal, assert_raises, assert_true
from mojj import Noun, numpy_flip, numpy_fliplr, numpy_flipud


def main() raises:
    var a = Noun(List[Int]([1, 2, 3, 4, 5, 6])).with_shape([2, 3])
    var ud = numpy_flipud(a)
    assert_equal(ud.int_values, [4, 5, 6, 1, 2, 3])
    ud.int_values[0] = 99
    assert_equal(a.int_values[0], 1)
    var lr = numpy_fliplr(a)
    assert_equal(lr.int_values, [3, 2, 1, 6, 5, 4])
    lr.int_values[0] = 11
    assert_equal(a.int_values[0], 1)
    var all_axes = numpy_flip(a)
    assert_equal(all_axes.int_values, [6, 5, 4, 3, 2, 1])
    all_axes.int_values[0] = 22
    assert_equal(a.int_values[0], 1)
    _ = numpy_flip(a, [0])
    assert_equal(a.int_values, [1, 2, 3, 4, 5, 6])
    var cube = a.with_shape([2, 1, 3])
    _ = numpy_flip(cube, 2)  # swap path along the last axis
    assert_equal(cube.int_values[0], 1)
    with assert_raises(contains="distinct"):
        _ = numpy_flip(a, [0, 0])
    var scalar = numpy_flip(Noun(7))
    assert_true(scalar.is_scalar() and scalar.int_value == 7)
    print("owned numpy flip replay passed")