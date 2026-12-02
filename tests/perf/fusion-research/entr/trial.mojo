"""Short fused versus eager timing sample for entr reductions."""
from std.benchmark import keep
from std.ffi import external_call
from std.memory import bitcast
from std.sys import argv
from std.time import perf_counter_ns
from mojj import Noun
from replay import check, evaluate


def measure[phrase: StringLiteral, compiled: Bool](mut y: Noun, reps: Int) raises -> Int:
    keep(evaluate[phrase, compiled](y))
    var sink: UInt64 = 0
    var start = perf_counter_ns()
    for i in range(reps):
        y.float_values[0] = Float64((i % 17) + 1) / 32.
        var result = evaluate[phrase, compiled](y)
        keep(result)
        sink ^= bitcast[DType.uint64](result)
    var elapsed = perf_counter_ns() - start
    print(phrase, y.length(), compiled, reps, elapsed, sink, sep=",")
    return elapsed


def median(mut elapsed: List[Int]) -> Int:
    for i in range(len(elapsed)):
        for j in range(i + 1, len(elapsed)):
            if elapsed[j] < elapsed[i]:
                var tmp = elapsed[i]
                elapsed[i] = elapsed[j]
                elapsed[j] = tmp
    return elapsed[len(elapsed) // 2]


def sample[phrase: StringLiteral](n: Int, seed: Int, fallback: Bool) raises:
    var data = List[Float64](capacity=n)
    var state = UInt64(seed)
    for i in range(n):
        state = state * 6364136223846793005 + 1442695040888963407
        data.append((Float64(state >> 11) * (1.0 / 9007199254740992.0) - 0.5) * 0.001 + 0.2)
    var y = Noun.from_owned_float64(data^)
    if fallback:
        y.float_values[n // 4] = bitcast[DType.float64](UInt64(0x7ff8000000123456))
        y.float_values[(3 * n) // 4] = bitcast[DType.float64](UInt64(0x7ff8000000043210))
    check[phrase](y)
    var reps = max(200, 200000 // n)
    var fused = List[Int]()
    var eager = List[Int]()
    for block in range(11):
        fused.append(measure[phrase, True](y, reps))
        eager.append(measure[phrase, False](y, reps))
    print("median", phrase, n, fallback, median(fused), median(eager), sep=",")


def main() raises:
  var seed = Int(argv()[1]) if len(argv()) > 1 else 117
  print("kind,phrase,n,fallback,fused_ns,eager_ns,sink")
  sample["numpy_sum of scipy_special_entr"](65536, seed, False)
  sample["numpy_sum of scipy_special_entr"](8192, seed + 3, True)
  sample["numpy_mean of scipy_special_entr"](65536, seed + 1, False)
  sample["numpy_mean of scipy_special_entr"](8192, seed + 5, True)