"""Compare the indexed producer with a handwritten strict width-positive FIR."""
from std.benchmark import keep
from std.memory import bitcast
from std.testing import assert_equal
from std.time import perf_counter_ns
from mojj import Noun
from probe import evaluate


def direct(x: Noun, w: Noun) -> Noun:
    var count = max(0, x.length() - w.length() + 1)
    var last = w.length() - 1
    var result = List[Float64](capacity=count)
    for i in range(count):
        var value = x.float_values[i + last] * w.float_values[0]
        for tap in range(last - 1, -1, -1):
            value = x.float_values[i + tap] * w.float_values[last - tap] + value
        result.append(value)
    return Noun.from_owned_float64(result^)


def measure[composed: Bool](mut x: Noun, w: Noun, block: Int, reps: Int) raises:
    var checksum: Float64 = 0
    var start = perf_counter_ns()
    for i in range(reps):
        x.float_values[0] = Float64(i % 17)
        var result: Noun
        comptime if composed:
            result = evaluate[True, True](x, w)
        else:
            result = direct(x, w)
        checksum += result.float_values[0]
        keep(result.float_values.unsafe_ptr())
    print(block, composed, reps, perf_counter_ns() - start, checksum, sep=",")


def main() raises:
    var signal = List[Float64]()
    for i in range(1024):
        signal.append(Float64((i * 31 + 2) % 43 - 21) / 7)
    var x = Noun.from_owned_float64(signal^)
    var w = Noun(List[Float64]([2., -3., 7., -0., 0.125]))
    var expr = evaluate[True, False](x, w)
    var hand = direct(x, w)
    var composed = evaluate[True, True](x, w)
    assert_equal(expr.dims(), hand.dims())
    assert_equal(expr.dims(), composed.dims())
    for i in range(expr.length()):
        var expected = bitcast[DType.uint64](expr.float_values[i])
        assert_equal(expected, bitcast[DType.uint64](hand.float_values[i]))
        assert_equal(expected, bitcast[DType.uint64](composed.float_values[i]))
    print("block,composed,reps,elapsed_ns,sink")
    for block in range(7):
        if block % 2 == 0:
            measure[False](x, w, block, 500)
            measure[True](x, w, block, 500)
        else:
            measure[True](x, w, block, 500)
            measure[False](x, w, block, 500)
