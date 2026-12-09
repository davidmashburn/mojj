"""Verify floor/residue gather indices for all rank-4 axis permutations."""
from std.collections import List
from std.testing import assert_equal

from mojj import Noun, numpy_transpose
from mojj.arrays import Gather, RavelAppend
from mojj.nouns import shape_size


def derived_transpose(source: Noun, axes: List[Int]) raises -> Noun:
    """Transpose using a flat gather map; axes must be a validated permutation."""
    var src_dims = source.dims()
    var out_dims = List[Int](capacity=source.rank)
    for axis in axes:
        out_dims.append(src_dims[axis])

    var size = shape_size(out_dims)
    var indices = List[Int](capacity=size)
    if size != 0:
        var src_strides = List[Int](length=source.rank, fill=1)
        for axis in range(source.rank - 2, -1, -1):
            src_strides[axis] = src_strides[axis + 1] * src_dims[axis + 1]
        for site in range(size):
            var prefix = site
            var index = 0
            for j in range(source.rank - 1, -1, -1):
                var extent = out_dims[j]
                var coordinate = prefix % extent
                prefix //= extent
                index += coordinate * src_strides[axes[j]]
            indices.append(index)

    var control = Noun(indices^).with_shape(out_dims)
    return Gather.dyad(control, RavelAppend.monad(source))


def labeled_source(dims: List[Int]) raises -> Noun:
    var size = shape_size(dims)
    var atoms = List[Int](capacity=size)
    for i in range(size):
        atoms.append(i)
    return Noun(atoms^).with_shape(dims)


def check_all_orders(source: Noun) raises -> Int:
    var checks = 0
    for a in range(4):
        for b in range(4):
            if a == b:
                continue
            for c in range(4):
                if c == a or c == b:
                    continue
                # The four axis labels sum to 6.
                var axes: List[Int] = [a, b, c, 6 - a - b - c]
                var expected = numpy_transpose(source, axes)
                var derived = derived_transpose(source, axes)
                assert_equal(derived.same_shape(expected), True)
                assert_equal(derived.dtype.tag, expected.dtype.tag)
                assert_equal(derived.int_values, expected.int_values)
                checks += 1
    return checks


def main() raises:
    var checks = 0
    for a in range(2):
        for b in range(2):
            for c in range(2):
                for d in range(2):
                    checks += check_all_orders(labeled_source([a, b, c, d]))
    assert_equal(checks, 16 * 24)

    var worked = labeled_source([2, 3, 4, 5])
    checks += check_all_orders(worked)
    var derived = derived_transpose(worked, [2, 0, 3, 1])
    assert_equal(derived.int_values[88], 94)
    print("Verified rank-4 shape/permutation pairs:", checks)
