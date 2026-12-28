"""Compare a bounded CSR phrase pipeline with the public Float64 API.

The adapter only makes nouns and passes results between phrases. See csr.md
for the exact-integer domain and the FMA/validation counterexamples.
"""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

import mojj as jj


comptime LOGICAL_PREFIX = "(tail of left) take right"
comptime ROW_MASK = "(curtail (less_equal table) (iota of tail)) and (behead (greater table) (iota of tail))"
comptime ROW_TOTALS = "(((plus insert) of (0.0 bind append)) rank 1) of (times rank 1)"


def _phrase[optimize: Bool](
    data: List[Float64], indices: List[Int], indptr: List[Int], x: List[Float64],
) raises -> jj.Noun:
    var offsets = jj.Noun(indptr)
    var values = jj.Expr[LOGICAL_PREFIX, optimize=optimize].dyad(offsets, jj.Noun(data))
    var columns = jj.Expr[LOGICAL_PREFIX, optimize=optimize].dyad(offsets, jj.Noun(indices))
    var selected = jj.Expr["gather", optimize=optimize].dyad(columns, jj.Noun(x))
    var products = jj.Expr["times", optimize=optimize].dyad(values, selected)
    var membership = jj.Expr[ROW_MASK, optimize=optimize].monad(offsets)
    return jj.Expr[ROW_TOTALS, optimize=optimize].dyad(membership, products)


def _exact(actual: jj.Noun, expected: List[Float64], label: String) raises:
    assert_true(actual.is_float64(), label)
    assert_equal(actual.dims(), List[Int]([len(expected)]), label)
    for i in range(len(expected)):
        assert_equal(
            bitcast[DType.uint64](actual.at(i).as_float()),
            bitcast[DType.uint64](expected[i]),
            label,
        )


def _case(
    label: String, data: List[Float64], indices: List[Int], indptr: List[Int],
    x: List[Float64], expected: List[Float64],
) raises:
    var native = jj.scipy_sparse_csr_matvec(
        data, indices, indptr, x, rows=len(indptr) - 1, cols=len(x),
    )
    _exact(jj.Noun(native), expected, label + " native")
    _exact(_phrase[True](data, indices, indptr, x), native, label + " optimized")
    _exact(_phrase[False](data, indices, indptr, x), native, label + " recursive")


def _exact_integer_fixtures() raises:
    _case("one entry", [-3.0], [1], [0, 1], [4.0, 5.0], [-15.0])
    # Repeated column 2, unsorted columns, and leading/interior/trailing empties.
    _case(
        "duplicate and empty rows", [2.0, 3.0, 4.0, 1.0], [2, 2, 1, 0],
        [0, 0, 2, 2, 4, 4], [2.0, 3.0, 4.0], [0.0, 20.0, 0.0, 14.0, 0.0],
    )
    _case(
        "signed products", [2.0, -3.0, 0.0, 4.0, -5.0], [2, 0, 1, 2, 0],
        [0, 3, 3, 5], [3.0, -2.0, -4.0], [-17.0, 0.0, -31.0],
    )
    _case(
        "exact cancellation", [7.0, -7.0, -0.0, 0.0], [1, 1, 0, 1],
        [0, 2, 4], [-0.0, 9.0], [0.0, 0.0],
    )

    # Simultaneously reach the stated count and magnitude bounds.
    var bound = Float64(1 << 20)
    var data = List[Float64](length=4096, fill=bound)
    var indices = List[Int](length=4096, fill=0)
    _case("positive domain boundary", data, indices, [0, 4096], [bound], [Float64(1 << 52)])
    _case("negative domain boundary", data, indices, [0, 4096], [-bound], [-Float64(1 << 52)])


def _empty_and_capacity_fixtures() raises:
    _case("zero columns", [], [], [0, 0, 0], [], [0.0, 0.0])
    _case("zero stored entries", [], [], [0, 0, 0, 0], [2.0], [0.0, 0.0, 0.0])
    _case("zero rows", [], [], [0], [2.0, -3.0], [])

    var nan = bitcast[DType.float64](UInt64(0x7ff8000000001234))
    var infinity = bitcast[DType.float64](UInt64(0x7ff0000000000000))
    # Clipping must happen before gathering or multiplying trailing capacity.
    _case("unused capacity", [2.0, nan, infinity], [0, -1, Int.MAX], [0, 1], [4.0], [8.0])
    _case("all capacity unused", [nan], [Int.MIN], [0, 0, 0], [], [0.0, 0.0])
    _case("zero rows with capacity", [infinity], [Int.MAX], [0], [], [])


def _fma_witness() raises:
    # (-1) + (1 + 2^-27) * (1 - 2^-27) is -2^-54 with FMA.
    # Materializing the second product first rounds it to 1, leaving +0.
    var epsilon = Float64(1.0) / Float64(1 << 27)
    var data = List[Float64]([-1.0, 1.0 + epsilon])
    var indices = List[Int]([0, 1])
    var indptr = List[Int]([0, 2])
    var x = List[Float64]([1.0, 1.0 - epsilon])
    _exact(
        jj.Noun(jj.scipy_sparse_csr_matvec(data, indices, indptr, x, rows=1, cols=2)),
        [-epsilon * epsilon], "native fused witness",
    )
    _exact(_phrase[True](data, indices, indptr, x), [0.0], "rounded product witness")
    _exact(_phrase[False](data, indices, indptr, x), [0.0], "rounded product witness recursive")


def _guard_witness() raises:
    # Native CSR rejects negative used columns; ordinary gather wraps them.
    with assert_raises(contains="CSR column index out of range"):
        _ = jj.scipy_sparse_csr_matvec([2.0], [-1], [0, 1], [4.0], rows=1, cols=1)
    _exact(_phrase[True]([2.0], [-1], [0, 1], [4.0]), [8.0], "unguarded negative column")
    _exact(_phrase[False]([2.0], [-1], [0, 1], [4.0]), [8.0], "unguarded negative column recursive")


def main() raises:
    _exact_integer_fixtures()
    _empty_and_capacity_fixtures()
    _fma_witness()
    _guard_witness()
    print("CSR phrases: both evaluation modes match native Float64 bits on the exact-integer fixtures.")
    print("Checked empty storage, ignored capacity, and explicit FMA/guard domain boundaries.")
