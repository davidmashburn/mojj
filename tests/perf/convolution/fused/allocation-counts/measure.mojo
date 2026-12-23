"""Bracket the existing real kernels; check all outputs after the scope closes."""
from std.benchmark import keep
from std.collections import List
from std.ffi import external_call
from std.sys import argv
from std.testing import assert_equal, assert_true

from mojj import Noun
from trial import EAGER, PUBLIC, run


def begin(enabled: Bool):
    external_call["allocation_scope_begin", NoneType](Int32(enabled))


def end() -> Tuple[UInt64, UInt64, UInt64]:
    var events: UInt64 = 0
    var size: UInt64 = 0
    var failed: UInt64 = 0
    external_call["allocation_scope_end", NoneType](
        Pointer(to=events), Pointer(to=size), Pointer(to=failed)
    )
    return (events, size, failed)


@no_inline
def allocate_and_release(length: Int):
    var values = List[Float64](length=length, fill=1.0)
    keep(values.unsafe_ptr())
    # The list is destroyed at function exit, before end() in the caller.


def check_counter() raises:
    begin(False)
    allocate_and_release(64)
    var disabled = end()
    assert_equal(disabled[0], UInt64(0))
    begin(True)
    var empty = end()
    assert_equal(empty[0], UInt64(0))
    begin(True)
    allocate_and_release(64)
    var control = end()
    assert_equal(control[0], UInt64(1))
    assert_equal(control[1], UInt64(512))
    assert_equal(control[2], UInt64(0))


def controls(enabled: Bool):
    # Prime the gate calls and their TLS before any retained scope.
    begin(False)
    _ = end()
    for sample in range(3):
        begin(enabled)
        var empty = end()
        print("empty", sample + 1, empty[0], empty[1], empty[2], sep=",")
        begin(enabled)
        allocate_and_release(64)
        var one = end()
        print("one_list", sample + 1, one[0], one[1], one[2], sep=",")
        begin(enabled)
        for _ in range(4):
            allocate_and_release(16)
        var four = end()
        print("four_lists", sample + 1, four[0], four[1], four[2], sep=",")


def check_output(value: Noun, n: Int, k: Int, offset: Int) raises -> Float64:
    assert_true(value.is_float64() and value.is_vector())
    assert_equal(value.length(), n - k + 1)
    var checksum: Float64 = 0
    for i in range(value.length()):
        # Independent exact-integer oracle for these binary-fraction fixtures.
        # Each product has denominator 32; all sums here are exact in Float64.
        var numerator = 0
        for j in range(k):
            var signal = ((i + j) * 7 + 3) % 31 - 15
            if i + j == 0:
                signal += 8 * offset
            var weight = ((k - 1 - j) * 5 + 2) % 17 - 7
            numerator += signal * weight
        assert_equal(value.float_values[i], Float64(numerator) / 32)
        checksum += value.float_values[i]
    return checksum


def measure[implementation: Int](
    mut signal: Noun, kernel: Noun, n: Int, k: Int, enabled: Bool, warmups: Int
) raises:
    for _ in range(warmups):
        var warm = run[implementation](signal, kernel)
        var checked = check_output(warm, n, k, 0)
        keep(warm.float_values.unsafe_ptr())
    var original = signal.float_values[0]
    for sample in range(3):
        signal.float_values[0] = original + Float64(sample)
        begin(enabled)
        var value = run[implementation](signal, kernel)
        var counts = end()
        # No correctness work, checksum, output destruction, or I/O in scope.
        var checksum = check_output(value, n, k, sample)
        keep(value.float_values.unsafe_ptr())
        print(
            "evaluation", sample + 1, counts[0], counts[1], counts[2],
            value.length(), checksum, sep=","
        )


def main() raises:
    var args = argv()
    var enabled = Bool(Int(args[2]))
    if args[1] == "controls":
        controls(enabled)
        return
    var n = Int(args[3])
    var k = Int(args[4])
    var warmups = Int(args[5])
    assert_true(n >= k and k > 0 and warmups >= 0)
    # Initialize the instrumentation before preparing the real input nouns.
    begin(False)
    _ = end()
    var data = List[Float64](capacity=n)
    var weights = List[Float64](capacity=k)
    for i in range(n):
        data.append(Float64((i * 7 + 3) % 31 - 15) / 8)
    for i in range(k):
        weights.append(Float64((i * 5 + 2) % 17 - 7) / 4)
    var signal = Noun.from_owned_float64(data^)
    var kernel = Noun.from_owned_float64(weights^)
    if args[1] == "phrase":
        measure[PUBLIC](signal, kernel, n, k, enabled, warmups)
    elif args[1] == "eager":
        measure[EAGER](signal, kernel, n, k, enabled, warmups)
    else:
        raise Error("expected controls, phrase, or eager")
