from std.collections import List
from std.math import isinf, isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj._accelerate import DenseBackend, accelerate_solve_available, try_dgesv
from mojj.nouns import Noun, NounDType
from mojj.solve import _finite_and_accelerate_safe, _solve_with_backend, solve


def _close(actual: Noun, expected: List[Float64], tolerance: Float64 = 1.0e-12) raises:
    assert_true(actual.is_float64())
    assert_equal(len(actual.float_values), len(expected))
    for index in range(len(expected)):
        assert_true(abs(actual.float_values[index] - expected[index]) <= tolerance)


def _check_backend(backend: DenseBackend) raises:
    # A zero leading diagonal forces a row interchange for both RHS columns.
    var a = Noun(List[Float64]([0., 2., 1., 3.])).with_shape([2, 2])
    var b = Noun(List[Float64]([4., 8.]))
    var x = _solve_with_backend(a, b, backend)
    _close(x, [2., 2.])
    assert_equal(x.dims(), List[Int]([2]))
    assert_equal(a.float_values, List[Float64]([0., 2., 1., 3.]))
    assert_equal(b.float_values, List[Float64]([4., 8.]))
    x.float_values[0] = 99.
    assert_equal(b.float_values[0], 4.)

    var rhs = Noun(List[Float64]([4., -2., 8., 1.])).with_shape([2, 2])
    var many = _solve_with_backend(a, rhs, backend)
    _close(many, [2., 4., 2., -1.])
    assert_equal(many.dims(), List[Int]([2, 2]))
    assert_equal(rhs.float_values, List[Float64]([4., -2., 8., 1.]))
    many.float_values[0] = 99.
    many._dimensions[0] = 99
    assert_equal(rhs.float_values[0], 4.)
    assert_equal(rhs.dims(), List[Int]([2, 2]))

    # Row-major packing, several pivots, and native/accelerated ordinary ranges.
    var n = 56
    var nrhs = 3
    var av = List[Float64](length=n * n, fill=0.)
    var bv = List[Float64](length=n * nrhs, fill=0.)
    var expected = List[Float64](length=n * nrhs, fill=0.)
    for row in range(n):
        for rhs_column in range(nrhs):
            expected[row * nrhs + rhs_column] = Float64(row - 2 * rhs_column) / 8.
        for column in range(n):
            av[row * n + column] = Float64((row * 7 + column * 3) % 11 - 5) / 16.
            if row == column:
                av[row * n + column] += Float64(n)
    for row in range(n):
        for rhs_column in range(nrhs):
            for column in range(n):
                bv[row * nrhs + rhs_column] += av[row * n + column] * expected[column * nrhs + rhs_column]
    var dense_a = Noun(av).with_shape([n, n])
    var dense_b = Noun(bv).with_shape([n, nrhs])
    var dense = _solve_with_backend(dense_a, dense_b, backend)
    _close(dense, expected, 2.0e-14)
    assert_equal(dense.dims(), List[Int]([n, nrhs]))

    var singular = Noun(List[Float64]([1., 2., 2., 4.])).with_shape([2, 2])
    with assert_raises(contains="zero pivot 2"):
        _ = _solve_with_backend(singular, b, backend)
    assert_equal(singular.float_values, List[Float64]([1., 2., 2., 4.]))
    assert_equal(b.float_values, List[Float64]([4., 8.]))


def _unsafe_ranges() raises:
    # Ordinary input magnitudes can generate a subnormal LU pivot. On the
    # measured Accelerate this returns INFO=0 with NaNs, exercising native retry.
    var retry_a = Noun(List[Float64]([1.0e10, 1.0e-150, 1.0e-150, 0.])).with_shape([2, 2])
    var retry_b = Noun(List[Float64]([1.0e10, 1.0e-150]))
    assert_true(_finite_and_accelerate_safe(retry_a.float_values))
    assert_true(_finite_and_accelerate_safe(retry_b.float_values))
    var raw_a = retry_a.float_values.copy()
    var raw_b = retry_b.float_values.copy()
    var pivots = List[Int32](length=2, fill=0)
    var control = try_dgesv(2, 1, raw_a, raw_b, pivots)
    var raw_nonfinite = isnan(raw_b[0]) or isinf(raw_b[0]) or isnan(raw_b[1]) or isinf(raw_b[1])
    print("Accelerate generated-subnormal control:", control, "nonfinite:", raw_nonfinite)
    _close(_solve_with_backend(retry_a, retry_b, DenseBackend.ACCELERATE), [1., 0.])

    # The accelerated experiment failed this well-conditioned subnormal scale.
    # Forced Accelerate must still obey preflight and use direct native divides.
    var tiny: Float64 = 8.691694759794e-311
    var a = Noun(List[Float64]([tiny, tiny / 2., tiny / 2., tiny])).with_shape([2, 2])
    var b = Noun(List[Float64]([tiny, tiny / 2., tiny / 2., tiny])).with_shape([2, 2])
    assert_true(not _finite_and_accelerate_safe(a.float_values))
    _close(_solve_with_backend(a, b, DenseBackend.ACCELERATE), [1., 0., 0., 1.])

    var huge = Noun(List[Float64]([1.0e300, 0., 0., 1.0e300])).with_shape([2, 2])
    var huge_b = Noun(List[Float64]([1.0e300, -1.0e300]))
    assert_true(not _finite_and_accelerate_safe(huge.float_values))
    _close(_solve_with_backend(huge, huge_b, DenseBackend.ACCELERATE), [1., -1.])

    var tiny_a = Noun(List[Float64]([1.0e-300])).with_shape([1, 1])
    var huge_rhs = Noun(List[Float64]([1.0e300]))
    with assert_raises(contains="nonfinite solution"):
        _ = solve(tiny_a, huge_rhs)

    # A finite zero answer can hide an overflowing factorization without this
    # separate guard; checking only the returned RHS would miss the failure.
    var overflow_a = Noun(List[Float64]([1.0e308, 1.0e308, -1.0e308, 1.0e308])).with_shape([2, 2])
    var overflow_b = Noun(List[Float64]([0., 1.]))
    with assert_raises(contains="nonfinite solution or factorization"):
        _ = solve(overflow_a, overflow_b)


def _empty_and_single() raises:
    var empty = Noun(List[Float64]())
    var empty_a = empty.with_shape([0, 0])
    var vector_result = solve(empty_a, empty)
    assert_equal(vector_result.dims(), List[Int]([0]))
    assert_equal(len(vector_result.float_values), 0)
    var matrix_result = solve(empty_a, empty.with_shape([0, 3]))
    assert_equal(matrix_result.dims(), List[Int]([0, 3]))
    var a = Noun(List[Float64]([2., 0., 0., 3.])).with_shape([2, 2])
    var no_rhs = solve(a, empty.with_shape([2, 0]))
    assert_equal(no_rhs.dims(), List[Int]([2, 0]))
    var singular = Noun(List[Float64]([0., 0., 0., 0.])).with_shape([2, 2])
    var no_singular_rhs = solve(singular, empty.with_shape([2, 0]))
    assert_equal(no_singular_rhs.dims(), List[Int]([2, 0]))
    var single = Noun(List[Float64]([4.])).with_shape([1, 1])
    var result = solve(single, Noun(List[Float64]([8.])))
    _close(result, [2.])
    assert_equal(result.rank, 1)
    var column = solve(single, Noun(List[Float64]([8., -4.])).with_shape([1, 2]))
    _close(column, [2., -1.])
    assert_equal(column.dims(), List[Int]([1, 2]))


def _invalid_inputs() raises:
    var good_a = Noun(List[Float64]([2., 0., 0., 3.])).with_shape([2, 2])
    var good_b = Noun(List[Float64]([2., 3.]))
    with assert_raises(contains="Float64"):
        _ = solve(Noun(List[Int]([1, 0, 0, 1])).with_shape([2, 2]), good_b)
    with assert_raises(contains="Float64"):
        _ = solve(good_a, Noun(List[Bool]([True, False])))
    with assert_raises():
        _ = solve(Noun(2.), good_b)
    with assert_raises():
        _ = solve(good_a, Noun(2.))
    with assert_raises(contains="square"):
        _ = solve(good_b, good_b)
    with assert_raises(contains="square"):
        _ = solve(Noun(List[Float64]([1., 2.])).with_shape([1, 2]), Noun(List[Float64]([1.])))
    with assert_raises(contains="leading axis"):
        _ = solve(good_a, Noun(List[Float64]([1.])))
    with assert_raises(contains="leading axis"):
        _ = solve(good_a, Noun(List[Float64]([1., 2.])).with_shape([1, 2]))
    with assert_raises():
        _ = solve(good_a, Noun(List[Float64]([1., 2.])).with_shape([2, 1, 1]))

    var shortened = good_a.copy()
    _ = shortened.float_values.pop()
    with assert_raises(contains="storage"):
        _ = solve(shortened, good_b)
    var no_dimensions = good_a.copy()
    no_dimensions._dimensions = List[Int]()
    with assert_raises(contains="dimensions"):
        _ = solve(no_dimensions, good_b)
    var negative = good_a.copy()
    negative._dimensions[0] = -1
    with assert_raises(contains="nonnegative"):
        _ = solve(negative, good_b)
    var overflowing = good_a.copy()
    overflowing._dimensions = [Int.MAX, Int.MAX]
    with assert_raises(contains="overflows"):
        _ = solve(overflowing, good_b)
    var extra_dimensions = good_b.copy()
    extra_dimensions._dimensions = [2]
    with assert_raises(contains="dimensions"):
        _ = solve(good_a, extra_dimensions)
    var inconsistent = good_b.copy()
    inconsistent.int_values.append(1)
    with assert_raises(contains="storage"):
        _ = solve(good_a, inconsistent)
    var wrong_dtype = good_b.copy()
    wrong_dtype.dtype = NounDType(99)
    with assert_raises(contains="Float64"):
        _ = solve(good_a, wrong_dtype)

    var nan = bitcast[DType.float64](UInt64(0x7ff8000000000042))
    var inf = bitcast[DType.float64](UInt64(0x7ff0000000000000))
    var bad_a = good_a.copy()
    bad_a.float_values[0] = nan
    with assert_raises(contains="finite inputs"):
        _ = solve(bad_a, good_b)
    var bad_b = good_b.copy()
    bad_b.float_values[0] = inf
    with assert_raises(contains="finite inputs"):
        _ = solve(good_a, bad_b)


def main() raises:
    _check_backend(DenseBackend.NATIVE)
    _check_backend(DenseBackend.AUTO)
    _check_backend(DenseBackend.ACCELERATE)
    _unsafe_ranges()
    _empty_and_single()
    _invalid_inputs()
    print("PASS scientific solve; Accelerate solve available:", accelerate_solve_available())
