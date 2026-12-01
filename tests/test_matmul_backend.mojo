from std.collections import List
from std.math import isinf, isnan
from std.testing import assert_equal, assert_raises, assert_true

from mojj._accelerate import DenseBackend, accelerate_available, try_dgemm, try_dgesv
from mojj.matmul import _matmul_with_backend, matmul, matmul_native
from mojj.nouns import Noun, NounDType


comptime _MISSING_LIBRARY = "/nonexistent/mojj-test-missing-accelerate.dylib"


def matrix(m: Int, n: Int, seed: Int) raises -> Noun:
    var values = List[Float64](length=m * n, fill=0.0)
    for i in range(len(values)):
        values[i] = Float64((i * 17 + seed * 13 + i // 97) % 61 - 30) / 16
    var dims: List[Int] = [m, n]
    return Noun(values).with_shape(dims)


def check_product(m: Int, k: Int, n: Int) raises:
    var a = matrix(m, k, 1)
    var b = matrix(k, n, 2)
    var before_a = a.copy()
    var before_b = b.copy()
    var native = matmul_native(a, b)
    var automatic = matmul(a, b)
    var forced = _matmul_with_backend(a, b, DenseBackend.ACCELERATE)
    var missing = _matmul_with_backend(a, b, DenseBackend.ACCELERATE, _MISSING_LIBRARY)
    var dims: List[Int] = [m, n]
    assert_equal(native.dims(), dims)
    assert_true(native.dtype == NounDType.FLOAT64)
    assert_equal(automatic.dims(), dims)
    assert_equal(forced.dims(), dims)
    assert_equal(missing.dims(), dims)
    for i in range(m):
        for j in range(n):
            var expected: Float64 = 0
            for t in range(k):
                expected += a.float_values[i * k + t] * b.float_values[t * n + j]
            # These bounded dyadic fixtures remain exact under FMA/reordering.
            assert_equal(native.float_values[i * n + j], expected)
            assert_equal(automatic.float_values[i * n + j], expected)
            assert_equal(forced.float_values[i * n + j], expected)
            assert_equal(missing.float_values[i * n + j], expected)
    assert_equal(a.float_values, before_a.float_values)
    assert_equal(b.float_values, before_b.float_values)


def main() raises:
    # Fixed kernels, dynamic tails/tiles, rectangles, and empty axes.
    for size in [1, 2, 3, 4, 7, 8, 16, 32, 64]:
        check_product(size, size, size)
    check_product(2, 3, 4)
    check_product(5, 37, 7)
    check_product(65, 33, 31)
    check_product(128, 32, 64)
    check_product(0, 3, 4)
    check_product(3, 0, 4)
    check_product(3, 4, 0)
    check_product(0, 0, 0)

    var a = matrix(2, 3, 1)
    var b = matrix(3, 2, 2)
    var wrong = matrix(4, 2, 2)
    with assert_raises():
        _ = matmul(a, wrong)
    with assert_raises():
        _ = matmul(Noun(Float64(1)), b)
    var vector: List[Float64] = [1, 2, 3]
    with assert_raises():
        _ = matmul(Noun(vector), b)
    var ints: List[Int] = [1, 2, 3, 4, 5, 6]
    var dims: List[Int] = [2, 3]
    with assert_raises():
        _ = matmul(Noun(ints).with_shape(dims), b)
    var bools: List[Bool] = [True, False, True, False, True, False]
    with assert_raises():
        _ = matmul(Noun(bools).with_shape(dims), b)

    var broken = a.copy()
    broken._dimensions = List[Int]()
    with assert_raises():
        _ = matmul(broken, b)
    broken = a.copy()
    broken._dimensions[0] = -2
    with assert_raises():
        _ = matmul(broken, b)
    broken = a.copy()
    broken._dimensions[0] = Int.MAX
    with assert_raises():
        _ = matmul(broken, b)
    broken = a.copy()
    _ = broken.float_values.pop()
    with assert_raises():
        _ = matmul(broken, b)
    var broken_empty = matrix(0, 3, 1)
    broken_empty.float_values.append(1)
    with assert_raises():
        _ = matmul(broken_empty, b)
    broken = b.copy()
    broken.float_values.clear()
    with assert_raises():
        _ = matmul(a, broken)
    # Both inputs are empty and valid, but the result cannot fit in addressable
    # Float64 storage even though its atom count fits in Int.
    var huge_empty = matrix(Int.MAX // 8 + 1, 0, 1)
    var zero_by_one = matrix(0, 1, 2)
    with assert_raises():
        _ = matmul(huge_empty, zero_by_one)
    with assert_raises():
        _ = matmul_native(huge_empty, zero_by_one)

    # Provider rejection must not touch buffers; the product fallback is also
    # exercised above through the actual dispatch function with a missing path.
    var av: List[Float64] = [1, 2, 3, 4]
    var bv: List[Float64] = [5, 6, 7, 8]
    var cv = List[Float64](length=4, fill=-7)
    var saved = cv.copy()
    assert_true(not try_dgemm(2, 2, 2, av, bv, cv, _MISSING_LIBRARY))
    assert_equal(cv, saved)
    var short_a: List[Float64] = [1]
    assert_true(not try_dgemm(2, 2, 2, short_a, bv, cv))
    assert_equal(cv, saved)
    assert_true(not try_dgemm(Int(Int32.MAX) + 1, 2, 2, av, bv, cv))
    assert_true(not try_dgemm(2, 2, 3, av, bv, cv))
    assert_true(not try_dgemm(0, 2, 2, av, bv, cv))
    assert_equal(cv, saved)
    if accelerate_available():
        assert_true(try_dgemm(2, 2, 2, av, bv, cv))
        var expected: List[Float64] = [19, 22, 43, 50]
        assert_equal(cv, expected)

    var pivots = List[Int32](length=2, fill=-7)
    var saved_av = av.copy()
    var saved_bv = bv.copy()
    var saved_pivots = pivots.copy()
    var absent = try_dgesv(2, 2, av, bv, pivots, _MISSING_LIBRARY)
    assert_true(not absent[0])
    assert_equal(av, saved_av)
    assert_equal(bv, saved_bv)
    assert_equal(pivots, saved_pivots)
    var bad_solve = try_dgesv(2, 2, short_a, bv, pivots)
    assert_true(not bad_solve[0])
    assert_equal(bv, saved_bv)
    assert_equal(pivots, saved_pivots)

    # Ordinary non-dyadic values allow backend rounding differences.
    var decimal_a = matrix(17, 19, 3)
    var decimal_b = matrix(19, 13, 4)
    for i in range(len(decimal_a.float_values)):
        decimal_a.float_values[i] /= 1.7
    for i in range(len(decimal_b.float_values)):
        decimal_b.float_values[i] /= 2.3
    var decimal_out = _matmul_with_backend(decimal_a, decimal_b, DenseBackend.ACCELERATE)
    for i in range(17):
        for j in range(13):
            var reference: Float64 = 0
            var magnitude: Float64 = 0
            for t in range(19):
                var term = decimal_a.float_values[i * 19 + t] * decimal_b.float_values[t * 13 + j]
                reference += term
                magnitude += abs(term)
            assert_true(abs(decimal_out.float_values[i * 13 + j] - reference) <= 5e-15 * magnitude)

    # Non-finite inputs use ordinary IEEE arithmetic in the native product.
    var special_values: List[Float64] = [Float64("inf"), Float64("nan")]
    var one_values: List[Float64] = [1]
    var special_dims: List[Int] = [2, 1]
    var one_dims: List[Int] = [1, 1]
    var special = matmul_native(Noun(special_values).with_shape(special_dims), Noun(one_values).with_shape(one_dims))
    assert_true(isinf(special.float_values[0]))
    assert_true(isnan(special.float_values[1]))

    # Exercise a subnormal result through automatic dispatch above crossover.
    var subnormal = matrix(64, 64, 1)
    var identity = matrix(64, 64, 2)
    for i in range(64 * 64):
        subnormal.float_values[i] = 1e-310
        identity.float_values[i] = 0
    for i in range(64):
        identity.float_values[i * 64 + i] = 1
    var subnormal_out = matmul(subnormal, identity)
    for i in range(64 * 64):
        assert_equal(subnormal_out.float_values[i], Float64(1e-310))
