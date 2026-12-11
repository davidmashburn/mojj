"""Interleave compiled and eager whole-array calls on the same owned input."""
from std.benchmark import keep
from std.ffi import external_call
from std.memory import bitcast
from std.sys import argv
from std.time import perf_counter_ns
from mojj import Noun
from replay import check, evaluate


def measure[phrase: StringLiteral, compiled: Bool](mut y: Noun, seed: Int, block: Int, reps: Int) raises:
    keep(evaluate[phrase, compiled](y))
    var sink: UInt64 = 0
    var cpu = external_call["clock", Int]()
    var start = perf_counter_ns()
    for i in range(reps):
        y.float_values[0] = Float64((seed + i) % 17 + 1) / 32.
        var result = evaluate[phrase, compiled](y)
        keep(result)
        sink ^= bitcast[DType.uint64](result)
    var elapsed = perf_counter_ns() - start
    print(phrase, seed, y.length(), block, compiled, reps, elapsed,
          external_call["clock", Int]() - cpu, sink, sep=",")


def trial[phrase: StringLiteral](seed: Int) raises:
    for n in [5, 1024, 8190, 65536, 524288]:
        var data = List[Float64](capacity=n)
        var state = UInt64(seed)
        for i in range(n):
            state = state * 6364136223846793005 + 1442695040888963407
            var v = Float64(state >> 11) * (1.0 / 9007199254740992.0)
            if seed % 2:
                v = (v - 0.5) * 0.0001 + 1.000003
            else:
                v = (v - 0.49) * 2.0
            data.append(v)
        var y = Noun.from_owned_float64(data^)
        # Held-out seeds select independent locations within each half of the
        # array. The first atom is updated during measurement.
        var first = 1 + Int((state >> 32) % UInt64(max(1, n // 2 - 1)))
        var last = n // 2 + Int((state >> 8) % UInt64(n - n // 2))
        if seed >= 900:
            y.float_values[last] = bitcast[DType.float64](UInt64(0x7ff8000000123456))
        if seed >= 1100:
            y.float_values[first] = bitcast[DType.float64](UInt64(0x7ff8000000043210))
        elif seed >= 1000:
            for index in range(first % 7 + 1, n, 7):
                y.float_values[index] = bitcast[DType.float64](UInt64(0x7ff8000000123456))
        if seed % 2 == 0:
            if n % 1024 == 0:
                y = y.with_shape([n // 1024, 32, 32])
            elif n % 3 == 0:
                y = y.with_shape([3, n // 3])
            else:
                y = y.with_shape([1, n, 1])
        check[phrase](y)
        var reps = max(4, 1000000 // n)
        for block in range(9):
            if (seed+block)%2 == 0:
                measure[phrase, True](y, seed, block, reps)
                measure[phrase, False](y, seed, block, reps)
            else:
                measure[phrase, False](y, seed, block, reps)
                measure[phrase, True](y, seed, block, reps)


def main() raises:
    var seed = Int(argv()[1])
    print("phrase,seed,n,block,fused,reps,ns,cpu_ticks,sink")
    trial["numpy.sum of numpy.absolute"](seed)
    trial["numpy.mean of numpy.absolute"](seed)
