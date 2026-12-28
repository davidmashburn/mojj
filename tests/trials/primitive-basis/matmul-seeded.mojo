"""A seeded point-free product for the uncontracted native matmul order.

Run with --fp-mode contract=off. See matmul-seeded.md for the value domain
and the validation, contraction, allocation, and provider boundaries.
"""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

import mojj as jj


comptime SEEDED_SUM = "(plus reflex insert) of reverse of (0.0 bind append)"
comptime PAIRED_SUM = "(" + SEEDED_SUM + ") of times"
comptime CANDIDATE = "((" + PAIRED_SUM + ") rank 1) table transpose"
comptime UNSEEDED = "(((plus reflex insert) of reverse of times) rank 1) table transpose"
# Keep every automatic-dispatch comparison below the current crossover.
comptime NATIVE_WORK_LIMIT = 40 * 40 * 40


def derived[optimize: Bool](a: jj.Noun, b: jj.Noun) raises -> jj.Noun:
    # The complete realization is one dyadic expression; host loops only
    # construct fixtures and compare results.
    return jj.Expr[CANDIDATE, optimize=optimize].dyad(a, b)


def same_float_bits(actual: jj.Noun, expected: jj.Noun) raises:
    assert_true(actual.is_float64() and expected.is_float64())
    assert_equal(actual.rank, expected.rank)
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.length(), expected.length())
    for index in range(expected.length()):
        assert_equal(
            bitcast[DType.uint64](actual.at(index).as_float()),
            bitcast[DType.uint64](expected.at(index).as_float()),
        )


def matrix(m: Int, n: Int, seed: Int) raises -> jj.Noun:
    var values = List[Float64](length=m * n, fill=0.0)
    for index in range(len(values)):
        values[index] = Float64((index * 17 + seed * 13 + index // 7) % 31 - 15) / 10.0
        if index % 11 == 0:
            values[index] = -0.0
    return jj.Noun(values^).with_shape([m, n])


def check(a: jj.Noun, b: jj.Noun) raises -> jj.Noun:
    var m = a.axis_length(0)
    var k = a.axis_length(1)
    var n = b.axis_length(1)
    assert_true(m * k * n < NATIVE_WORK_LIMIT)
    var before_a = a.copy()
    var before_b = b.copy()
    var native = jj.matmul_native(a, b)
    assert_equal(native.dims(), List[Int]([m, n]))
    same_float_bits(derived[True](a, b), native)
    same_float_bits(derived[False](a, b), native)
    same_float_bits(jj.matmul(a, b), native)
    same_float_bits(a, before_a)
    same_float_bits(b, before_b)
    return native^


def check_product(m: Int, k: Int, n: Int) raises:
    _ = check(matrix(m, k, 1), matrix(k, n, 2))


def controls[optimize: Bool]() raises:
    var a = jj.Noun(List[Float64]([1.0, 1.0e16, -1.0e16])).with_shape([1, 3])
    var b = jj.Noun(List[Float64]([1.0, 1.0, 1.0])).with_shape([3, 1])
    # Ordinary dot right-groups the original order and returns one.
    same_float_bits(
        jj.Expr["dot", optimize=optimize].dyad(a, b),
        jj.Noun(List[Float64]([1.0])).with_shape([1, 1]),
    )
    same_float_bits(
        jj.Expr[UNSEEDED, optimize=optimize].dyad(a, b),
        derived[optimize](a, b),
    )

    a = jj.Noun(List[Float64]([-1.0, -1.0])).with_shape([1, 2])
    b = jj.Noun(List[Float64]([0.0, 0.0])).with_shape([2, 1])
    var negative_zero = jj.Noun(List[Float64]([-0.0])).with_shape([1, 1])
    # Reversal alone fixes grouping, but misses the native positive seed.
    same_float_bits(jj.Expr["dot", optimize=optimize].dyad(a, b), negative_zero)
    same_float_bits(jj.Expr[UNSEEDED, optimize=optimize].dyad(a, b), negative_zero)

    var ints = jj.Noun(List[Int]([1, 2, 3, 4])).with_shape([2, 2])
    with assert_raises(contains="Float64"):
        _ = jj.matmul_native(ints, ints)
    with assert_raises(contains="Float64"):
        _ = jj.matmul(ints, ints)
    same_float_bits(
        derived[optimize](ints, ints),
        jj.Noun(List[Float64]([7.0, 10.0, 15.0, 22.0])).with_shape([2, 2]),
    )
    var vector = jj.Noun(List[Float64]([2.0, 3.0]))
    with assert_raises(contains="rank-two"):
        _ = jj.matmul_native(vector, vector)
    with assert_raises(contains="rank-two"):
        _ = jj.matmul(vector, vector)
    same_float_bits(derived[optimize](vector, vector), jj.Noun(13.0))


def known_answers() raises:
    var a = jj.Noun(List[Float64]([1.0, 2.0, 3.0, 4.0, 5.0, 6.0])).with_shape([2, 3])
    var b = jj.Noun(List[Float64]([0.5, 1.0, 1.5, 2.0, 2.5, 3.0])).with_shape([3, 2])
    same_float_bits(
        check(a, b),
        jj.Noun(List[Float64]([11.0, 14.0, 24.5, 32.0])).with_shape([2, 2]),
    )
    var zero = jj.Noun(List[Float64]([0.0])).with_shape([1, 1])
    for row in List[List[Float64]]([
        List[Float64]([1.0, 1.0e16, -1.0e16]),
        List[Float64]([-0.0, 0.0, -0.0]),
    ]):
        same_float_bits(
            check(jj.Noun(row).with_shape([1, 3]),
                  jj.Noun(List[Float64]([1.0, 1.0, 1.0])).with_shape([3, 1])),
            zero,
        )
    for width in [1, 2]:
        same_float_bits(
            check(jj.Noun(List[Float64](length=width, fill=-1.0)).with_shape([1, width]),
                  jj.Noun(List[Float64](length=width, fill=0.0)).with_shape([width, 1])),
            zero,
        )
    same_float_bits(
        check(jj.Noun(List[Float64]()).with_shape([2, 0]),
              jj.Noun(List[Float64]()).with_shape([0, 3])),
        jj.Noun(List[Float64](length=6, fill=0.0)).with_shape([2, 3]),
    )
    # (1 + 2^-27) * (1 - 2^-27) rounds to 1. With the preceding -1,
    # separate multiply/add returns +0; a fused second step gives -2^-54.
    var above_one = bitcast[DType.float64](UInt64(0x3ff0000002000000))
    var below_one = bitcast[DType.float64](UInt64(0x3feffffffc000000))
    same_float_bits(
        check(jj.Noun(List[Float64]([-1.0, above_one])).with_shape([1, 2]),
              jj.Noun(List[Float64]([1.0, below_one])).with_shape([2, 1])),
        zero,
    )


def main() raises:
    for m in range(4):
        for k in range(4):
            for n in range(4):
                check_product(m, k, n)
    check_product(4, 4, 4)
    check_product(8, 8, 8)
    check_product(3, 33, 7)
    check_product(33, 3, 5)
    check_product(2, 3, 33)
    known_answers()
    controls[True]()
    controls[False]()
    print("Seeded matmul: 69 shape fixtures and 7 known answers match native and below-threshold dispatch in both Expr modes.")
    print("Checked unseeded/grouping controls and rank/dtype boundaries; contraction must be off.")
