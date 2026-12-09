"""Verify rank-2 flip-all index construction against numpy_flip and gather."""
from std.collections import List
from std.testing import assert_equal

from mojj import Noun, numpy_flip
from mojj.arrays import Gather, RavelAppend
from mojj.nouns import shape_size


def source_flat_index(flat: Int, out_height: Int, out_width: Int) -> Int:
    """Row-major flip-all: rowPart * outWidth + colPart on watershed grid."""
    var out_row = flat // out_width
    var out_col = flat % out_width
    var row_part = (out_height - 1) - out_row
    var col_part = (out_width - 1) - out_col
    return row_part * out_width + col_part


def derived_flip_all(source: Noun) raises -> Noun:
    var out_height = source.dims()[0]
    var out_width = source.dims()[1]
    var out_dims = List[Int]()
    out_dims.append(out_height)
    out_dims.append(out_width)
    var width = shape_size(out_dims)
    var indices = List[Int]()
    for flat in range(width):
        indices.append(source_flat_index(flat, out_height, out_width))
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
            var expected = numpy_flip(source)
            var derived = derived_flip_all(source)
            assert_equal(derived.same_shape(expected), True)
            assert_equal(derived.int_values, expected.int_values)
            checks += 1
    print("Verified rank-2 flip-all shapes with extents 0 through 2:", checks)