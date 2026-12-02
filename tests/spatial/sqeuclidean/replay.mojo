"""Offline domain and provider-sensitive tests for squared Euclidean distance."""

from std.collections import List
from std.math import isinf, isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import scipy_spatial_distance_sqeuclidean
from mojj._accelerate import load_ddot, open_ddot_library
from mojj.spatial_distance import _sqeuclidean


def overflow_boundary(n: Int, head: UInt64, scalar_bits: UInt64) raises:
    var x = List[Float64](length=n, fill=bitcast[DType.float64](UInt64(0x5e40000000000000)))
    x[0] = bitcast[DType.float64](head)
    var zeros = List[Float64](length=n, fill=0.)
    var scalar = _sqeuclidean(x, zeros, "/missing-mojj-sqeuclidean-library")
    assert_equal(bitcast[DType.uint64](scalar), scalar_bits)
    var public = scipy_spatial_distance_sqeuclidean(x, zeros)
    var library = open_ddot_library()
    if library:
        var provider = load_ddot(library.value())
        assert_equal(public, provider.apply(x, 0, x, 0, n))
    else:
        assert_equal(public, scalar)


def main() raises:
    var empty = List[Float64]()
    assert_equal(bitcast[DType.uint64](scipy_spatial_distance_sqeuclidean(empty, empty)), UInt64(0))
    assert_equal(bitcast[DType.uint64](scipy_spatial_distance_sqeuclidean([-0.], [0.])), UInt64(0))
    assert_equal(scipy_spatial_distance_sqeuclidean([7., -2., 5.], [3., 1., 5.]), 25.)
    with assert_raises(contains="equal-length"):
        _ = scipy_spatial_distance_sqeuclidean([1.], [2., 3.])
    var inf = bitcast[DType.float64](UInt64(0x7ff0000000000000))
    assert_true(isinf(scipy_spatial_distance_sqeuclidean([1.], [inf])))
    assert_true(isnan(scipy_spatial_distance_sqeuclidean([0., inf], [0., inf])))

    # On the pinned M4 SciPy wheel these produce 0x7feffffffffffffe and
    # +infinity respectively. The offline oracle follows the local provider.
    overflow_boundary(9, 0x5feffffffffffffe, 0x7feffffffffffffc)
    overflow_boundary(5, 0x5fefffffffffffff, 0x7feffffffffffffe)
