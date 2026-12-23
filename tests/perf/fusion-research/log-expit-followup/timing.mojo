"""Paired vector measurements for the uninstrumented NaN replay."""
from std.benchmark import keep
from std.ffi import external_call
from std.memory import bitcast
from std.testing import assert_equal
from std.time import perf_counter_ns

from mojj import Noun, scipy_special_log_expit
from replay import reduce, uncounted


@no_inline
def eager[mean: Bool](y: Noun) raises -> Float64:
    return reduce[mean](scipy_special_log_expit(y))


def measure[mean: Bool, replay: Bool](y: Noun, reps: Int) raises -> Tuple[Int, Int]:
    var cpu = external_call["clock", Int]()
    var start = perf_counter_ns()
    for _ in range(reps):
        keep(y.float_values.unsafe_ptr())
        comptime if replay:
            keep(uncounted[mean](y))
        else:
            keep(eager[mean](y))
    var elapsed = Int(perf_counter_ns() - start)
    return elapsed, external_call["clock", Int]() - cpu


def compare[mean: Bool](y: Noun, scenario: String) raises:
    var reps = 262144 // y.length()
    var expected = bitcast[DType.uint64](eager[mean](y))
    assert_equal(bitcast[DType.uint64](uncounted[mean](y)), expected)
    for block in range(12):
        var baseline: Tuple[Int, Int]
        var candidate: Tuple[Int, Int]
        if block % 2:
            candidate = measure[mean, True](y, reps)
            baseline = measure[mean, False](y, reps)
        else:
            baseline = measure[mean, False](y, reps)
            candidate = measure[mean, True](y, reps)
        print(Int(mean), scenario, y.length(), block, reps, baseline[0], candidate[0],
              baseline[1], candidate[1], sep=",")


def both(y: Noun, scenario: String) raises:
    compare[False](y, scenario)
    compare[True](y, scenario)


def main() raises:
    print("mean,case,length,block,reps,eager_ns,replay_ns,eager_cpu,replay_cpu")
    for n in [128, 8192, 65536]:
        var x = List[Float64](capacity=n)
        for i in range(n):
            x.append(Float64((i * 37) % 257 - 128) / 16.)
        both(Noun(x), "finite")
        var first = bitcast[DType.float64](UInt64(0x7ff0000000000001))
        var second = bitcast[DType.float64](UInt64(0x7ff0000007654321))
        var early = x.copy()
        early[0] = first
        early[1] = second
        both(Noun(early), "early")
        x[n - 2] = first
        x[n - 1] = second
        both(Noun(x), "late")
