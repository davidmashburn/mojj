"""Verify rank-3 full axis reversal index construction against numpy_transpose."""
from std.collections import List
from std.testing import assert_equal

from mojj import Noun, numpy_transpose
from mojj.arrays import Gather, RavelAppend
from mojj.nouns import shape_size


def source_flat_index(flat: Int, src_dims: List[Int], out_dims: List[Int]) -> Int:
    """Row-major gather index under numpy_transpose (reverse all axes)."""
    var out_w = out_dims[len(out_dims) - 1]
    var mid_w = out_dims[1]
    var src_mid = src_dims[len(src_dims) - 1]
    var src_lead = src_dims[1] * src_dims[2]
    var inner = flat // out_w
    var out_col = flat % out_w
    var out_row = inner % mid_w
    var z = inner // mid_w
    return out_col * src_lead + out_row * src_mid + z


def derived_reverse_rank3(source: Noun) raises -> Noun:
    var src_dims = source.dims()
    var out_dims = List[Int]()
    for i in range(2, -1, -1):
        out_dims.append(src_dims[i])
    var width = shape_size(out_dims)
    var indices = List[Int]()
    for flat in range(width):
        indices.append(source_flat_index(flat, src_dims, out_dims))
    var control = Noun(indices).with_shape(out_dims)
    return Gather.dyad(control, RavelAppend.monad(source))


def main() raises:
    var checks = 0
    for d0 in range(3):
        for d1 in range(3):
            for d2 in range(3):
                var size = shape_size([d0, d1, d2])
                var ints = List[Int]()
                for i in range(size):
                    ints.append(i + 10)
                var source = Noun(ints.copy()).with_shape([d0, d1, d2])
                var expected = numpy_transpose(source)
                var derived = derived_reverse_rank3(source)
                assert_equal(derived.same_shape(expected), True)
                assert_equal(derived.int_values, expected.int_values)
                checks += 1
    print("Verified rank-3 full transpose shapes with extents 0 through 2:", checks)