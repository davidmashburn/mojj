"""Correctness only: path to trusted LP64 OpenBLAS, optional fixture directory."""
from std.collections import List
from std.ffi import OwnedDLHandle
from std.sys import argv
from std.testing import assert_equal, assert_raises, assert_true
import mojj as jj
from mojj.openblas import _OpenBLASMatmul
from mojj.nouns import NounDType


def matrix(m: Int, n: Int, seed: Int) raises -> jj.Noun:
    var values = List[Float64](length=m * n, fill=0.0)
    for i in range(len(values)):
        values[i] = Float64((i * 17 + seed * 13 + i // 97) % 61 - 30) / 16
    var dims: List[Int] = [m, n]
    return jj.Noun(values).with_shape(dims)


def check_product[origin: Origin[mut=False]](
    mut provider: _OpenBLASMatmul[origin], m: Int, k: Int, n: Int, seed: Int,
) raises:
    var a = matrix(m, k, seed)
    var b = matrix(k, n, seed + 7)
    var before_a = a.copy()
    var before_b = b.copy()
    var result = provider.matmul(a, b)
    var dims: List[Int] = [m, n]
    assert_equal(result.dims(), dims)
    assert_true(result.dtype == NounDType.FLOAT64)
    # Independent integer oracle: inputs are integer numerators over 16.
    # At these sizes every product/sum is exact, regardless of FMA/order.
    for i in range(m):
        for j in range(n):
            var numerator = 0
            for t in range(k):
                var ai = i * k + t
                var bi = t * n + j
                numerator += ((ai * 17 + seed * 13 + ai // 97) % 61 - 30) * (
                    (bi * 17 + (seed + 7) * 13 + bi // 97) % 61 - 30
                )
            assert_equal(result.float_values[i * n + j], Float64(numerator) / 256)
    assert_equal(a.float_values, before_a.float_values)
    assert_equal(b.float_values, before_b.float_values)
    # Repeated outputs do not alias each other or their inputs.
    var again = provider.matmul(a, b)
    if len(result.float_values):
        var saved = result.float_values.copy()
        again.float_values[0] += 100
        if len(a.float_values):
            a.float_values[0] += 200
        assert_equal(result.float_values, saved)


def check_rejection[origin: Origin[mut=False]](mut provider: _OpenBLASMatmul[origin]) raises:
    var a = matrix(2, 3, 1)
    var b = matrix(3, 2, 2)
    with assert_raises(contains="inner dimensions"):
        _ = provider.matmul(a, matrix(4, 2, 2))
    with assert_raises(contains="rank-two"):
        _ = provider.matmul(jj.Noun(Float64(1)), b)
    var vector: List[Float64] = [1, 2, 3]
    with assert_raises(contains="rank-two"):
        _ = provider.matmul(jj.Noun(vector), b)
    var ints: List[Int] = [1, 2, 3, 4, 5, 6]
    var dims: List[Int] = [2, 3]
    with assert_raises(contains="Float64"):
        _ = provider.matmul(jj.Noun(ints).with_shape(dims), b)
    var bools: List[Bool] = [True, False, True, False, True, False]
    with assert_raises(contains="Float64"):
        _ = provider.matmul(jj.Noun(bools).with_shape(dims), b)
    var broken = a.copy()
    broken._dimensions.clear()
    with assert_raises(contains="shape metadata"):
        _ = provider.matmul(broken, b)
    broken = a.copy()
    broken._dimensions[0] = -1
    with assert_raises(contains="nonnegative"):
        _ = provider.matmul(broken, b)
    broken = a.copy()
    broken._dimensions[0] = Int.MAX
    with assert_raises(contains="overflows"):
        _ = provider.matmul(broken, b)
    broken = a.copy()
    _ = broken.float_values.pop()
    with assert_raises(contains="storage"):
        _ = provider.matmul(broken, b)
    broken = b.copy()
    broken.float_values.clear()
    with assert_raises(contains="storage"):
        _ = provider.matmul(a, broken)
    var broken_empty = matrix(0, 3, 1)
    broken_empty.float_values.append(1)
    with assert_raises(contains="storage"):
        _ = provider.matmul(broken_empty, b)
    # Huge valid empty inputs exercise guards without enormous allocations.
    var huge_output = matrix(Int.MAX // 8 + 1, 0, 1)
    with assert_raises(contains="byte count"):
        _ = provider.matmul(huge_output, matrix(0, 1, 2))
    var huge_m = matrix(Int(Int32.MAX) + 1, 0, 1)
    with assert_raises(contains="LP64"):
        _ = provider.matmul(huge_m, matrix(0, 0, 2))
    var huge_k = matrix(0, Int(Int32.MAX) + 1, 1)
    with assert_raises(contains="LP64"):
        _ = provider.matmul(huge_k, matrix(Int(Int32.MAX) + 1, 0, 2))
    with assert_raises(contains="LP64"):
        _ = provider.matmul(matrix(0, 0, 1), matrix(0, Int(Int32.MAX) + 1, 2))


def owned_result(path: String) raises -> jj.Noun:
    var library = OwnedDLHandle(path)
    var provider = jj.load_openblas_matmul(library)
    var a = matrix(2, 2, 1)
    var b = matrix(2, 2, 8)
    return provider.matmul(a, b)


def bad_provider(path: String, message: String) raises:
    var library = OwnedDLHandle(path)
    with assert_raises(contains=message):
        _ = jj.load_openblas_matmul(library)
    # Each rejection fixture aborts if its DGEMM was used as an ABI probe.
    var calls = library.get_function[Int32]("fixture_gemm_calls")
    assert_equal(calls(), Int32(0))


def main() raises:
    var args = argv()
    if len(args) != 2 and len(args) != 3:
        raise Error("usage: test_openblas LIBRARY [FIXTURE_DIRECTORY]")
    with assert_raises():
        _ = OwnedDLHandle("/nonexistent/mojj-test-openblas.so")
    # The result remains usable after inputs, provider and owner have gone.
    var survived = owned_result(args[1])
    var native = jj.matmul_native(matrix(2, 2, 1), matrix(2, 2, 8))
    assert_equal(survived.float_values, native.float_values)
    var library = OwnedDLHandle(args[1])
    var provider = jj.load_openblas_matmul(library)
    assert_true(provider.configuration().startswith("OpenBLAS 0.3."))
    print("Provider:", provider.configuration())
    var config = provider.configuration()
    config += " mutated copy"
    assert_true(config != provider.configuration())
    for size in [1, 2, 3, 4, 7, 8, 16, 32, 40, 64, 128]:
        check_product(provider, size, size, size, 1)
    for seed in range(7):
        check_product(provider, 128, 32, 64, seed)
    check_product(provider, 2, 3, 4, 1)
    check_product(provider, 5, 37, 7, 2)
    check_product(provider, 65, 33, 31, 3)
    if len(args) == 3:
        var count_calls = library.get_function[Int32]("fixture_gemm_calls")
        var before = count_calls()
        check_product(provider, 0, 3, 4, 1)
        check_product(provider, 3, 0, 4, 1)
        check_product(provider, 3, 4, 0, 1)
        check_product(provider, 0, 0, 0, 1)
        check_rejection(provider)
        assert_equal(count_calls(), before)
        var config_calls = library.get_function[Int32]("fixture_config_calls")
        assert_equal(config_calls(), Int32(1))
    else:
        check_product(provider, 0, 3, 4, 1)
        check_product(provider, 3, 0, 4, 1)
        check_product(provider, 3, 4, 0, 1)
        check_product(provider, 0, 0, 0, 1)
        check_rejection(provider)
    # Multiple callers and resolved objects: serial, with separate outputs.
    var second = jj.load_openblas_matmul(library)
    check_product(second, 5, 3, 7, 4)
    check_product(provider, 7, 5, 3, 5)
    var another_owner = OwnedDLHandle(args[1])
    var third = jj.load_openblas_matmul(another_owner)
    check_product(third, 3, 7, 5, 6)
    check_product(second, 5, 7, 3, 7)
    if len(args) == 3:
        var prefix = String(args[2]) + "/"
        bad_provider(prefix + "missing-config.so", "openblas_get_config")
        bad_provider(prefix + "ilp64.so", "ILP64")
        bad_provider(prefix + "missing-gemm.so", "cblas_dgemm")
        bad_provider(prefix + "null-config.so", "null configuration")
        bad_provider(prefix + "long-config.so", "not terminated")
        bad_provider(prefix + "unknown.so", "verified OpenBLAS")
        bad_provider(prefix + "no-cblas.so", "without CBLAS")
    print("OpenBLAS retained matmul correctness checks passed (serial callers)")
