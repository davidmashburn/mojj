"""Verify numpy_flipud numpy_fliplr matches monadic numpy_flip on rank-2."""
from std.collections import List
from std.testing import assert_equal

from mojj import Noun, numpy_flip, numpy_fliplr, numpy_flipud
from mojj.nouns import shape_size


def derived_flip_compose(source: Noun) raises -> Noun:
    return numpy_flipud(numpy_fliplr(source))


def main() raises:
    var checks = 0
    for src_height in range(3):
        for src_width in range(3):
            var ints = List[Int]()
            for i in range(shape_size([src_height, src_width])):
                ints.append(i + 11)
            var source = Noun(ints.copy()).with_shape([src_height, src_width])
            var expected = numpy_flip(source)
            var derived = derived_flip_compose(source)
            assert_equal(derived.same_shape(expected), True)
            assert_equal(derived.int_values, expected.int_values)
            checks += 1
    print("Verified rank-2 flip-all composition with extents 0 through 2:", checks)