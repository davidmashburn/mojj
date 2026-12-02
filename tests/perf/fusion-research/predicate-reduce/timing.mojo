"""Paired runs on identical inputs, with alternating order and checked results."""

from std.benchmark import keep
from std.memory import bitcast
from std.sys import argv
from std.testing import assert_equal
from std.time import perf_counter_ns

from mojj.nouns import Noun
from mojj.numpy_predicates import _Predicate
from mojj.numpy_truth import _Truth
from trial_support import evaluate


@no_inline
def value[predicate: Int, kind: Int, fused: Bool](y: Noun) raises -> Int:
    var result = evaluate[predicate, kind, fused](y)
    comptime if kind == _Truth.COUNT:
        return result.int_value
    else:
        return Int(result.bool_value)


def measure[predicate: Int, kind: Int, fused: Bool](
    mut y: Noun, name: String, block: Int, reps: Int, expected: Int,
) raises:
    var n = y.length()
    var sink = 0
    var start = perf_counter_ns()
    for i in range(reps):
        if n > 2:
            # Every Float64 scenario starts with a negative finite interior.
            # The modified value retains its classification in every scenario.
            if y.is_float64():
                y.float_values[n // 2] = -Float64(1 + (i & 7))
            elif y.is_int():
                y.int_values[n // 2] = -1 - (i & 7)
            else:
                y.bool_values[n // 2] = Bool(i & 1)
        var result = value[predicate, kind, fused](y)
        keep(result)
        sink += result
    var elapsed = perf_counter_ns() - start
    assert_equal(sink, reps * expected)
    print(name, n, block, fused, reps, elapsed, sink, sep=",")


def pair[predicate: Int, kind: Int](
    mut y: Noun, name: String, reps: Int, seed: Int, *, fast_fused: Bool = False,
) raises:
    var expected = value[predicate, kind, False](y)
    assert_equal(value[predicate, kind, True](y), expected)
    # The M4 runtime clock ticks in microseconds. Long batches keep the
    # first-match and constant paths well above that quantization.
    var fused_reps = max(reps, 65536) if fast_fused else reps
    for block in range(8):
        if (block + seed) % 2:
            measure[predicate, kind, False](y, name, block, reps, expected)
            measure[predicate, kind, True](y, name, block, fused_reps, expected)
        else:
            measure[predicate, kind, True](y, name, block, fused_reps, expected)
            measure[predicate, kind, False](y, name, block, reps, expected)


def main() raises:
    var seed = Int(argv()[1])
    print("case,n,block,fused,reps,ns,sink")
    for n in [0, 5, 1024, 65536, 524288]:
        var reps = max(32, min(12000, 524288 // max(1, n)))
        var state = UInt64(seed)
        var data = List[Float64](capacity=n)
        for _ in range(n):
            state = state * 6364136223846793005 + 1442695040888963407
            data.append(-Float64(1 + (state >> 60)))
        var y = Noun.from_owned_float64(data^)
        pair[_Predicate.NAN, _Truth.ANY](y, "f_any_nan_none", reps, seed)
        pair[_Predicate.FINITE, _Truth.COUNT](y, "f_count_finite_all", reps, seed)
        pair[_Predicate.SIGN, _Truth.ALL](y, "f_all_sign_all", reps, seed)
        if n:
            var first = y.float_values[0]
            var last = y.float_values[n - 1]
            # Positive signaling NaN makes isnan true, finite and signbit false.
            var missing = bitcast[DType.float64](UInt64(0x7ff0000000000101))
            y.float_values[0] = missing
            pair[_Predicate.NAN, _Truth.ANY](y, "f_any_nan_first", reps, seed, fast_fused=True)
            pair[_Predicate.FINITE, _Truth.COUNT](y, "f_count_finite_first_missing", reps, seed)
            pair[_Predicate.SIGN, _Truth.ALL](y, "f_all_sign_first_false", reps, seed, fast_fused=True)
            y.float_values[0] = first
            y.float_values[n - 1] = missing
            pair[_Predicate.NAN, _Truth.ANY](y, "f_any_nan_last", reps, seed)
            pair[_Predicate.FINITE, _Truth.COUNT](y, "f_count_finite_last_missing", reps, seed)
            pair[_Predicate.SIGN, _Truth.ALL](y, "f_all_sign_last_false", reps, seed)
            y.float_values[n - 1] = last
        var integers = Noun(List[Int](length=n, fill=-1))
        var bools = Noun(List[Bool](length=n, fill=True))
        pair[_Predicate.SIGN, _Truth.ALL](integers, "i_all_sign_all", reps, seed)
        pair[_Predicate.FINITE, _Truth.COUNT](integers, "i_count_finite_all", reps, seed, fast_fused=True)
        pair[_Predicate.NAN, _Truth.ANY](bools, "b_any_nan_none", reps, seed, fast_fused=True)
