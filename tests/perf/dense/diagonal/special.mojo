"""Probe competing NaN payloads and other exceptional diagonal products."""
from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_raises
from mojj import Noun
from guarded import guarded
from trial import Method, bits, generic, input, public


def main() raises:
    var patterns: List[UInt64] = [0x7FF8000000000042, 0xFFF8000000000043,
        0x7FF0000000000044, 0x7FF0000000000000, 0xFFF0000000000000,
        0x8000000000000000, 0x0000000000000001, 0x3FF0000000000000]
    var direct_mismatches = 0
    var blas_mismatches = 0
    var guard_mismatches = 0
    var checked = 0
    for left_offset in range(len(patterns)):
        for right_offset in range(len(patterns)):
            var av = List[Float64]()
            var bv = List[Float64]()
            for i in range(6):
                av.append(bitcast[DType.float64, 1](patterns[(i + left_offset) % len(patterns)]))
                bv.append(bitcast[DType.float64, 1](patterns[(i + right_offset) % len(patterns)]))
            var a = Noun.from_owned_float64(av^).with_shape([2, 3])
            var b = Noun.from_owned_float64(bv^).with_shape([3, 2])
            var expected = generic(a, b)
            var direct = public[Method.DIRECT.code](a, b)
            var blas = public[Method.BLAS.code](a, b)
            var guard = guarded(a, b)
            for i in range(2):
                checked += 1
                if bits(direct.float_values[i]) != bits(expected.float_values[i]):
                    direct_mismatches += 1
                    print("direct_bits_mismatch", left_offset, right_offset, i,
                        bits(expected.float_values[i]), bits(direct.float_values[i]), sep=",")
                if bits(blas.float_values[i]) != bits(expected.float_values[i]):
                    blas_mismatches += 1
                if bits(guard.float_values[i]) != bits(expected.float_values[i]):
                    guard_mismatches += 1
    print("exceptional_competing_payloads", checked, direct_mismatches, blas_mismatches, guard_mismatches, sep=",")
    assert_equal(guard_mismatches, 0)

    # Include finite inputs whose intermediate products/sums overflow.
    var overflow: List[Float64] = [1.0e308, -1.0e308, 2., -2., 0., -0.]
    for shift in range(len(overflow)):
        var av = List[Float64]()
        var bv = List[Float64]()
        for i in range(6):
            av.append(overflow[(i + shift) % len(overflow)])
            bv.append(overflow[(2 * i + shift) % len(overflow)])
        var a = Noun.from_owned_float64(av^).with_shape([2, 3])
        var b = Noun.from_owned_float64(bv^).with_shape([3, 2])
        var expected = generic(a, b)
        var actual = guarded(a, b)
        for i in range(2):
            assert_equal(bits(actual.float_values[i]), bits(expected.float_values[i]))
    print("finite_overflow_guarded,12,passed")

    var xi = Noun(List[Int]([Int.MAX, 1])).with_shape([2, 1])
    var yi = Noun(List[Int]([1, 2])).with_shape([1, 2])
    with assert_raises(contains="overflow"):
        _ = guarded(xi, yi)
    var a = input(2, 2, 3)
    var b = input(2, 3, 7)
    _ = b.float_values.pop()
    with assert_raises(contains="noun index out of range"):
        _ = guarded(a, b)
    with assert_raises(contains="contracted axes"):
        _ = guarded(a, input(3, 2, 7))
    var empty_left = input(2, 0, 3)
    var empty_right = input(0, 3, 7)
    assert_equal(guarded(empty_left, empty_right).as_floats(),
        generic(empty_left, empty_right).as_floats())
    print("guarded_observable_errors_and_empty,passed")

    var nan = bitcast[DType.float64, 1](UInt64(0x7FF8000000000042))
    var finite_a = Noun(List[Float64]([1., 2.])).with_shape([2, 1])
    var extra_column = Noun(List[Float64]([3., 4., nan])).with_shape([1, 3])
    var offdiagonal_expected = generic(finite_a, extra_column)
    var offdiagonal_actual = guarded(finite_a, extra_column)
    assert_equal(offdiagonal_actual.as_floats(), List[Float64]([3., 8.]))
    for i in range(2):
        assert_equal(bits(offdiagonal_actual.float_values[i]), bits(offdiagonal_expected.float_values[i]))
    print("offdiagonal_float_nan_only,2,passed")
