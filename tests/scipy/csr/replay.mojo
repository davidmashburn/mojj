"""Analytic and SciPy 1.18.0 CSR matrix–vector fixtures."""

from std.collections import List
from std.math import inf, isnan
from std.memory import bitcast
from std.testing import assert_raises, assert_true

from mojj import scipy_sparse_csr_matvec


def exact(actual: List[Float64], expected: List[Float64]) raises:
    assert_true(len(actual) == len(expected))
    for i in range(len(actual)):
        assert_true(bitcast[DType.uint64](actual[i]) == bitcast[DType.uint64](expected[i]))


def main() raises:
    # [[0, 0, 5], [0, 0, 0], [1, 4, 0], [0, 0, 0]] with repeated,
    # unsorted columns. Reuse the same buffers for two right-hand sides.
    var data = List[Float64]([2., 3., 4., 1.])
    var cols = List[Int]([2, 2, 1, 0])
    var offsets = List[Int]([0, 2, 2, 4, 4])
    exact(scipy_sparse_csr_matvec(data, cols, offsets, [2., 3., 4.], rows=4, cols=3),
          [20., 0., 14., 0.])
    exact(scipy_sparse_csr_matvec(data, cols, offsets, [-1., 2., -2.], rows=4, cols=3),
          [-10., 0., 7., 0.])

    # Sorting or pre-summing the duplicate column changes this row to +1.
    exact(scipy_sparse_csr_matvec([1e16, 1., -1e16], [0, 1, 0], [0, 3],
                                  [1., 1.], rows=1, cols=2), [0.])
    # (1 + 2^-27)*(1 - 2^-27) - 1 = -2^-54 with fused accumulation.
    var epsilon = Float64(1.) / Float64(1 << 27)
    exact(scipy_sparse_csr_matvec([-1., 1. + epsilon], [0, 1], [0, 2],
                                  [1., 1. - epsilon], rows=1, cols=2), [-epsilon * epsilon])
    # An absent column never multiplies its infinity; an explicit zero does.
    var exceptional = scipy_sparse_csr_matvec([0., -0., 2.], [1, 0, 0], [0, 1, 2, 3, 3],
                                              [3., inf[DType.float64]()], rows=4, cols=2)
    assert_true(isnan(exceptional[0]))
    exact([exceptional[1], exceptional[2], exceptional[3]], [0., 6., 0.])

    exact(scipy_sparse_csr_matvec([], [], [0, 0, 0], [], rows=2, cols=0), [0., 0.])
    exact(scipy_sparse_csr_matvec([], [], [0], [1.], rows=0, cols=1), [])
    # Valid trailing capacity is outside the logical matrix's row intervals.
    exact(scipy_sparse_csr_matvec([2., 3.], [0, -1], [0, 1], [4.], rows=1, cols=1), [8.])
    exact(scipy_sparse_csr_matvec([1.], [Int.MAX], [0], [], rows=0, cols=0), [])

    for shape in [(Int.MIN, 0), (0, -1)]:
        with assert_raises(contains="nonnegative"):
            _ = scipy_sparse_csr_matvec([], [], [0], [], rows=shape[0], cols=shape[1])
    for rows in [0, Int.MAX]:
        with assert_raises(contains="indptr length"):
            _ = scipy_sparse_csr_matvec([], [], [], [], rows=rows, cols=0)
    with assert_raises(contains="vector length"):
        _ = scipy_sparse_csr_matvec([], [], [0], [], rows=0, cols=Int.MAX)
    with assert_raises(contains="equal length"):
        _ = scipy_sparse_csr_matvec([2.], [], [0, 1], [3.], rows=1, cols=1)
    with assert_raises(contains="start at zero"):
        _ = scipy_sparse_csr_matvec([2.], [0], [1, 1], [3.], rows=1, cols=1)
    for end in [Int.MIN, -1, 2, Int.MAX]:
        with assert_raises(contains="final row offset"):
            _ = scipy_sparse_csr_matvec([2.], [0], [0, end], [3.], rows=1, cols=1)
    for middle in [Int.MIN, -1, 2, Int.MAX]:
        with assert_raises(contains="nondecreasing"):
            _ = scipy_sparse_csr_matvec([2.], [0], [0, middle, 1], [3.], rows=2, cols=1)
    for col in [Int.MIN, -1, 1, Int.MAX]:
        with assert_raises(contains="column index"):
            _ = scipy_sparse_csr_matvec([2.], [col], [0, 0, 1], [3.], rows=2, cols=1)
