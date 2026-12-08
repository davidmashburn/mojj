"""Verify rank-2 transpose index construction against numpy_transpose and gather."""
from std.collections import List
from std.testing import assert_equal

from mojj import Noun, numpy_transpose
from mojj.arrays import Gather, RavelAppend
from mojj.nouns import shape_size


def source_flat_index(flat: Int, src_width: Int, out_width: Int) -> Int:
    """Row-major transpose: outCol * srcWidth + outRow."""
    var out_row = flat // out_width
    var out_col = flat % out_width
    return out_col * src_width + out_row


def derived_transpose(source: Noun) raises -> Noun:
    var src_height = source.dims()[0]
    var src_width = source.dims()[1]
    var out_dims = List[Int]()
    out_dims.append(src_width)
    out_dims.append(src_height)
    var out_width = src_height
    var width = shape_size(out_dims)
    var indices = List[Int]()
    for flat in range(width):
        indices.append(source_flat_index(flat, src_width, out_width))
    var control = Noun(indices).with_shape(out_dims)
    return Gather.dyad(control, RavelAppend.monad(source))


def main() raises:
    var checks = 0
    for src_height in range(3):
        for src_width in range(3):
            var ints = List[Int]()
            for i in range(shape_size([src_height, src_width])):
                ints.append(i + 11)
            var source = Noun(ints.copy()).with_shape([src_height, src_width])
            var expected = numpy_transpose(source)
            var derived = derived_transpose(source)
            assert_equal(derived.same_shape(expected), True)
            assert_equal(derived.int_values, expected.int_values)
            checks += 1
    print("Verified rank-2 transpose shapes with extents 0 through 2:", checks)