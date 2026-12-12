"""Scope only the unchanged real evaluation; validate after closing the gate."""
from std.benchmark import keep
from std.collections import List
from std.math import inf, isnan
from std.memory import bitcast
from std.sys import argv
from std.testing import assert_equal, assert_true

from mojj import Noun
from measure import begin, end, controls
from trial import EAGER, PUBLIC, direct, run


def values(text: StringSlice) raises -> Noun:
    var tokens = text.split()
    # Match the existing finite trial's exact input capacities: eager copies
    # preserve spare capacity, which would otherwise affect requested bytes.
    var data = List[Float64](capacity=len(tokens))
    for token in tokens:
        data.append(bitcast[DType.float64](Int64(Int(token))))
    return Noun.from_owned_float64(data^)


def measure_case[implementation: Int](
    signal: Noun, kernel: Noun, oracle: StringSlice,
    enabled: Bool, warmups: Int, sample: Int,
) raises:
    # All stdin decoding, input ownership and warm-up are outside the scope.
    for _ in range(warmups):
        var warm = run[implementation](signal, kernel)
        keep(warm.float_values.unsafe_ptr())
    begin(enabled)
    var value = run[implementation](signal, kernel)
    var counts = end()
    # The actual eager reference runs AFTER the scope, including in cold runs.
    var eager = run[EAGER](signal, kernel)
    var candidate = direct(signal, kernel)
    assert_true(value.is_float64() and value.is_vector())
    assert_equal(value.dims(), eager.dims())
    assert_equal(value.length(), signal.length() - kernel.length() + 1)
    var expected = oracle.split()
    assert_equal(len(expected), value.length())
    var independent_bits = 0
    var nan_count = 0
    var positive_inf = 0
    var negative_inf = 0
    var negative_zero = 0
    var first_nan = -1
    var first_nan_bits: UInt64 = 0
    var last_nan_bits: UInt64 = 0
    var differences = 0
    var first_difference = -1
    var candidate_bits: UInt64 = 0
    var eager_bits: UInt64 = 0
    for i in range(value.length()):
        var bits = bitcast[DType.uint64](value.float_values[i])
        var reference = bitcast[DType.uint64](eager.float_values[i])
        assert_equal(bits, reference)
        if expected[i] == "nan":
            # Invalid arithmetic / competing payloads have no independent bit rule.
            assert_true(isnan(value.float_values[i]))
            assert_true((bits & UInt64(0x0008000000000000)) != 0)
        else:
            assert_equal(bits, bitcast[DType.uint64](Int64(Int(expected[i]))))
            independent_bits += 1
        if isnan(value.float_values[i]):
            nan_count += 1
            if first_nan == -1:
                first_nan = i
                first_nan_bits = bits
            last_nan_bits = bits
        positive_inf += Int(value.float_values[i] == inf[DType.float64]())
        negative_inf += Int(value.float_values[i] == -inf[DType.float64]())
        negative_zero += Int(bits == UInt64(0x8000000000000000))
        var raw = bitcast[DType.uint64](candidate.float_values[i])
        if raw != reference:
            differences += 1
            if first_difference == -1:
                first_difference = i
                candidate_bits = raw
                eager_bits = reference
    keep(value.float_values.unsafe_ptr())
    print(
        sample, counts[0], counts[1], counts[2], value.length(), independent_bits,
        nan_count, positive_inf, negative_inf, negative_zero, first_nan,
        first_nan_bits, last_nan_bits, differences, first_difference,
        candidate_bits, eager_bits, sep=",",
    )


def main() raises:
    var args = argv()
    var enabled = Bool(Int(args[2]))
    if args[1] == "controls":
        controls(enabled)
        return
    var warmups = Int(args[3])
    assert_true(warmups == 0 or warmups == 1)
    begin(False)
    _ = end()
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    var sample = 0
    for line in source.splitlines():
        var fields = line.split("|")
        var signal = values(fields[0])
        var kernel = values(fields[1])
        sample += 1
        var warm = warmups if sample == 1 else 0
        if args[1] == "phrase":
            measure_case[PUBLIC](signal, kernel, fields[2], enabled, warm, sample)
        elif args[1] == "eager":
            measure_case[EAGER](signal, kernel, fields[2], enabled, warm, sample)
        else:
            raise Error("expected controls, phrase, or eager")
