"""Verify rank-2 flipud index construction against numpy.flipud and gather."""
from std.collections import List
from std.testing import assert_equal

from mojj import Noun, numpy_flipud
from mojj.arrays import Gather, RavelAppend
from mojj.nouns import shape_size


def source_flat_index(flat: Int, src_height: Int, out_width: Int) -> Int:
    """Row-major flipud: (srcHeight - 1 - outRow) * outWidth + outCol."""
    var out_row = flat // out_width
    var out_col = flat % out_width
    return (src_height - 1 - out_row) * out_width + out_col


def derived_flipud(source: Noun) raises -> Noun:
    var src_height = source.dims()[0]
    var src_width = source.dims()[1]
    var out_dims = List[Int]()
    out_dims.append(src_height)
    out_dims.append(src_width)
    var out_width = src_width
    var width = shape_size(out_dims)
    var indices = List[Int]()
    for flat in range(width):
        indices.append(source_flat_index(flat, src_height, out_width))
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
            var expected = numpy_flipud(source)
            var derived = derived_flipud(source)
            assert_equal(derived.same_shape(expected), True)
            assert_equal(derived.int_values, expected.int_values)
            checks += 1
    print("Verified rank-2 flipud shapes with extents 0 through 2:", checks)