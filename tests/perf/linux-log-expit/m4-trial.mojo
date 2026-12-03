"""Isolated whole-array log_expit eager/compiled comparison; build before/after registry edit."""
from std.benchmark import keep
from std.memory import bitcast
from std.sys import argv
from std.time import perf_counter_ns
from mojj import Expr, Noun, scipy_special_log_expit, numpy_sum, numpy_mean
from mojj.strings import _Verb

@no_inline
def evaluate[mean: Bool, compiled: Bool](y: Noun) raises -> Float64:
    comptime if compiled:
        comptime if mean:
            return Expr["numpy_mean of scipy_special_log_expit"].monad(y).as_float()
        else:
            return Expr["numpy_sum of scipy_special_log_expit"].monad(y).as_float()
    else:
        var mapped = scipy_special_log_expit(y)
        comptime if mean:
            return numpy_mean(mapped).as_float()
        else:
            return numpy_sum(mapped).as_float()

@no_inline
def measure[mean: Bool, compiled: Bool](mut y: Noun, reps: Int) raises -> Int:
    var sink: UInt64 = 0
    var start = perf_counter_ns()
    for i in range(reps):
        # Mutable runtime input prevents hoisting; both paths see the same sequence.
        y.float_values[0] = Float64((i % 17) - 8) / 32.
        var result = evaluate[mean, compiled](y)
        keep(result)
        sink ^= bitcast[DType.uint64](result)
    keep(sink)
    return perf_counter_ns() - start


def sample[mean: Bool](label: String, n: Int, seed: Int, fallback: Bool) raises:
    var data = List[Float64](capacity=n)
    var state = UInt64(seed)
    for _ in range(n):
        state = state * 6364136223846793005 + 1442695040888963407
        data.append((Float64(state >> 11) / 9007199254740992. - 0.5) * 16.)
    var y = Noun.from_owned_float64(data^)
    if fallback:
        y.float_values[n // 4] = bitcast[DType.float64](UInt64(0x7ff8000000123456))
        y.float_values[(3 * n) // 4] = bitcast[DType.float64](UInt64(0x7ff8000000043210))
    var eager = evaluate[mean, False](y)
    var compiled = evaluate[mean, True](y)
    if bitcast[DType.uint64](eager) != bitcast[DType.uint64](compiled):
        raise Error("timed input mismatch")
    var reps = min(5000, max(32, 2000000 // n))
    # Explicit equal warm-up. Counterbalanced adjacent pairs include identical work.
    for _ in range(5):
        _ = measure[mean, False](y, 4)
        _ = measure[mean, True](y, 4)
    for block in range(15):
        var eager_ns: Int
        var compiled_ns: Int
        var compiled_first = (block + seed) % 2 == 0
        if compiled_first:
            compiled_ns = measure[mean, True](y, reps)
            eager_ns = measure[mean, False](y, reps)
        else:
            eager_ns = measure[mean, False](y, reps)
            compiled_ns = measure[mean, True](y, reps)
        print(label, mean, n, fallback, seed, block, reps, compiled_first,
              compiled_ns, eager_ns, sep=",")


def main() raises:
    var args = argv()
    var label = String(args[1]) if len(args) > 1 else "unspecified"
    var seed = Int(args[2]) if len(args) > 2 else 117
    print("binary,mean,n,fallback,seed,block,reps,compiled_first,compiled_ns,eager_ns")
    for n in [32, 8192, 65536]:
        sample[False](label, n, seed, False)
        sample[True](label, n, seed + 1, False)
        sample[False](label, n, seed + 2, True)
        sample[True](label, n, seed + 3, True)
