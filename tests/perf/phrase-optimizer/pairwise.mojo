"""Measure public pairwise phrases on finite and conflicting-NaN inputs."""
from std.benchmark import keep
from std.collections import List
from std.memory import bitcast
from std.time import perf_counter_ns
from mojj import Expr, Noun

comptime VARIATIONS = 17
comptime BLOCKS = 9
comptime TARGET_NS = 3_000_000

@no_inline
def invoke[case_id: Int](x: Noun) raises -> Float64:
    comptime if case_id == 0:
        return Expr["sqrt of numpy.mean of square of halve"].monad(x).as_float()
    elif case_id == 1 or case_id == 4:
        return Expr["numpy.sum of square of double"].monad(x).as_float()
    elif case_id == 2:
        return Expr["numpy.sum of numpy.absolute of divide"].monad(x).as_float()
    else:
        return Expr["numpy.sum of square"].monad(x).as_float()

def vary(mut x: Noun, variant: Int):
    x.float_values[0] = Float64(variant + 1) / 13.0
    x.float_values[x.length() - 1] = Float64(2 * variant + 1) / 17.0

def sample[case_id: Int, calibration: Bool = False](mut x: Noun, reps: Int) raises -> Float64:
    var sink = UInt64(0)
    var start = perf_counter_ns()
    for i in range(reps):
        vary(x, i % VARIATIONS)
        keep(x.float_values.unsafe_ptr())
        var result = invoke[case_id](x)
        keep(result)
        sink ^= bitcast[DType.uint64](result)
    var elapsed = Float64(perf_counter_ns() - start)
    keep(sink)
    if elapsed < 0 or (elapsed == 0 and not calibration):
        raise Error("Nonpositive timer")
    return elapsed

def run[case_id: Int](name: String, n: Int) raises:
    var xs = List[Float64](length=n, fill=0.0)
    for i in range(n):
        xs[i] = Float64((i * 37) % 127 + 1) / 129.0
    comptime if case_id == 4:
        xs[3] = bitcast[DType.float64](UInt64(0x7ff8000000000001))
        xs[4] = bitcast[DType.float64](UInt64(0xfff0000000000042))
    var x = Noun.from_owned_float64(xs^)
    for variant in range(VARIATIONS):
        vary(x, variant)
        print("bits", name, n, variant, bitcast[DType.uint64](invoke[case_id](x)), sep=",")
    var calibration_reps = VARIATIONS
    var elapsed = Float64(0)
    for _ in range(5):
        elapsed = sample[case_id, True](x, calibration_reps)
        if elapsed > 0:
            break
        calibration_reps *= 4
    if elapsed <= 0:
        raise Error("Calibration unresolved")
    var estimate = Int(Float64(TARGET_NS * calibration_reps) / elapsed)
    var reps = (max(VARIATIONS, min(100_000, estimate)) // VARIATIONS) * VARIATIONS
    for block in range(BLOCKS):
        var elapsed = sample[case_id](x, reps)
        print("time", name, n, block, reps, elapsed / Float64(reps), sep=",")

def main() raises:
    for n in [16, 8192, 65536]:
        run[0]("rms_halve", n)
        run[1]("sum_square_double", n)
        run[2]("sum_abs_reciprocal", n)
        run[3]("sum_square_control", n)
        run[4]("conflicting_nan_square_double", n)
