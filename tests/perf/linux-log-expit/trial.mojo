"""One cell/arm per process, derived from the existing M4 log_expit trial.

Arguments: n case seed reps compiled mean timed. All are runtime integers.
timed=0 is clock-free validation, including the exact rolling result sink.
"""
from std.benchmark import keep
from std.memory import bitcast
from std.sys import argv
from std.time import perf_counter_ns
from std.testing import assert_equal, assert_true
from mojj import Expr, Noun, scipy_special_log_expit, numpy_sum, numpy_mean
from mojj._mapped_numpy_sum import _mapped_numpy_sum_kernel
from mojj.scipy_special import LogExpit


struct Case(ImplicitlyCopyable):
    var code: Int

    def __init__(out self, code: Int) raises:
        if code < 0 or code > 4:
            raise Error("unsupported input case")
        self.code = code

    comptime FINITE = 0
    comptime SINGLE_QUIET = 1
    comptime SINGLE_SIGNALING = 2
    comptime CONFLICT_AB = 3
    comptime CONFLICT_BA = 4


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


@always_inline
def mix(sink: UInt64, bits: UInt64) -> UInt64:
    # An ordered rolling hash avoids XOR's even-repetition NaN cancellation.
    return (sink ^ bits) * UInt64(6364136223846793005) + UInt64(1442695040888963407)


def mutate(mut y: Noun, i: Int):
    if y.length():
        y.float_values[0] = Float64((i % 17) - 8) / 32.


@no_inline
def loop[mean: Bool, compiled: Bool](mut y: Noun, reps: Int) raises -> UInt64:
    var sink = UInt64(117)
    for i in range(reps):
        mutate(y, i)
        var result = evaluate[mean, compiled](y)
        keep(result)
        sink = mix(sink, bitcast[DType.uint64](result))
    keep(sink)
    return sink


def run[mean: Bool, compiled: Bool](n: Int, input_case: Case, seed: Int, reps: Int, timed: Bool) raises:
    assert_true(n >= 0 and reps > 0)
    assert_true(input_case.code == Case.FINITE or n >= 9)
    var data = List[Float64](capacity=n)
    var state = UInt64(seed)
    for _ in range(n):
        state = state * 6364136223846793005 + 1442695040888963407
        data.append((Float64(state >> 11) / 9007199254740992. - 0.5) * 16.)
    if input_case.code == Case.SINGLE_QUIET:
        data[n - 1] = bitcast[DType.float64](UInt64(0x7ff8000000123456))
    elif input_case.code == Case.SINGLE_SIGNALING:
        data[n - 1] = bitcast[DType.float64](UInt64(0xfff0000000043210))
    elif input_case.code == Case.CONFLICT_AB or input_case.code == Case.CONFLICT_BA:
        var a = UInt64(0x7ff8000000123456)
        var b = UInt64(0xfff0000000043210)
        if input_case.code == Case.CONFLICT_BA:
            a, b = b, a
        data[n // 4] = bitcast[DType.float64](a)
        data[(3 * n) // 4] = bitcast[DType.float64](b)
    var y = Noun.from_owned_float64(data^)
    # Confirm the intended successful-reader versus conflicting-payload route
    # on the exact benchmark input, outside the clock, in both library trees.
    var probe = _mapped_numpy_sum_kernel[mean, LogExpit](y)
    if input_case.code == Case.CONFLICT_AB or input_case.code == Case.CONFLICT_BA:
        assert_true(not probe, "conflicting NaNs must select eager fallback")
    else:
        assert_true(Bool(probe), "finite/single-payload reader must be available")
    # Check the original input and every mutation state, outside the clock.
    assert_equal(bitcast[DType.uint64](evaluate[mean, False](y)),
                 bitcast[DType.uint64](evaluate[mean, True](y)))
    var expected = List[UInt64](capacity=17)
    var oracle = UInt64(117)
    for i in range(17):
        mutate(y, i)
        var eager = bitcast[DType.uint64](evaluate[mean, False](y))
        var expression = bitcast[DType.uint64](evaluate[mean, True](y))
        assert_equal(eager, expression, "mutation-state result bits")
        expected.append(eager)
        oracle = mix(oracle, eager)
    var wanted = UInt64(117)
    for i in range(reps):
        wanted = mix(wanted, expected[i % 17])
    # Equal warmup for the selected arm; both paths were checked above.
    _ = loop[mean, compiled](y, 17)
    var ns = Int(0)
    var sink: UInt64
    if timed:
        var start = perf_counter_ns()
        sink = loop[mean, compiled](y, reps)
        ns = perf_counter_ns() - start
    else:
        sink = loop[mean, compiled](y, reps)
    assert_equal(sink, wanted, "timed result bits (including NaN payload/sign)")
    print("n,case,seed,reps,compiled,mean,ns,sink,wanted,oracle,first_bits,last_bits")
    print(n, input_case.code, seed, reps, Int(compiled), Int(mean), ns, sink, wanted,
          oracle, expected[0], expected[(reps - 1) % 17], sep=",")


def main() raises:
    var args = argv()
    assert_equal(len(args), 8)
    var n = Int(args[1])
    var input_case = Case(Int(args[2]))
    var seed = Int(args[3])
    var reps = Int(args[4])
    var compiled = Int(args[5])
    var mean = Int(args[6])
    var timed = Int(args[7])
    assert_true((compiled == 0 or compiled == 1) and (mean == 0 or mean == 1) and (timed == 0 or timed == 1))
    if mean:
        if compiled:
            run[True, True](n, input_case, seed, reps, Bool(timed))
        else:
            run[True, False](n, input_case, seed, reps, Bool(timed))
    else:
        if compiled:
            run[False, True](n, input_case, seed, reps, Bool(timed))
        else:
            run[False, False](n, input_case, seed, reps, Bool(timed))
