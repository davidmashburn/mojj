"""Compare a withheld composition through public Expr and the individual native words."""
from std.benchmark import keep
from std.memory import bitcast
from std.sys import argv
from std.testing import assert_equal
from std.time import perf_counter_ns
from mojj import Expr, Noun, numpy_add, numpy_diff


comptime source = "(numpy.add bind 0.125) of ((numpy.diff axis _1) of (2.5 bind numpy.add))"


def evaluate[planned: Bool](x: Noun) raises -> Noun:
    comptime if planned:
        return Expr[source].monad(x)
    return numpy_add(numpy_diff(numpy_add(Noun(2.5), x), -1), Noun(0.125))


def check(x: Noun) raises:
    var want = evaluate[False](x)
    var got = evaluate[True](x)
    assert_equal(got.dtype == want.dtype, True)
    assert_equal(got.dims(), want.dims())
    for i in range(len(want.float_values)):
        assert_equal(bitcast[DType.uint64](got.float_values[i]),
                     bitcast[DType.uint64](want.float_values[i]))


def measure[planned: Bool](mut x: Noun, reps: Int, block: Int) raises:
    var warm = evaluate[planned](x)
    keep(warm.float_values.unsafe_ptr())
    var sink: Float64 = 0
    var start = perf_counter_ns()
    for rep in range(reps):
        x.float_values[0] = Float64(rep % 23)
        var result = evaluate[planned](x)
        keep(result.float_values.unsafe_ptr())
        sink += result.float_values[0]
    print(x.length(), block, planned, reps, perf_counter_ns() - start,
          bitcast[DType.uint64](sink), sep=",")


def main() raises:
    var args = argv()
    var special = Noun(List[Float64]([
        -0., 0., bitcast[DType.float64](UInt64(0x7ff8000000000011)), 1.e16,
        -1., -1.e16, bitcast[DType.float64](UInt64(0xfff0000000000000)), 0.125,
    ]))
    check(special)
    special.set_shape(List[Int]([2, 4]))
    check(special)
    for n in [0, 1, 2, 7, 127, 129, 257]:
        var x = List[Float64](capacity=n)
        for i in range(n):
            x.append(Float64((i * 13) % 101 - 32) / 7.)
        check(Noun.from_owned_float64(x^))
    if len(args) == 1:
        print("PASS public Expr: seven lengths, adversarial Float64s, rank-two fallback")
        return
    print("n,block,expr,reps,total_ns,sink")
    for n in [32, 1024, 8192]:
        var x = List[Float64](capacity=n)
        for i in range(n):
            x.append(Float64((i * 13) % 101 - 32) / 7.)
        var input = Noun.from_owned_float64(x^)
        var reps = max(30, 300000 // n)
        for block in range(7):
            if block % 2:
                measure[True](input, reps, block)
                measure[False](input, reps, block)
            else:
                measure[False](input, reps, block)
                measure[True](input, reps, block)
