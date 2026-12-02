"""Measure public expressions against the corresponding separately evaluated words."""
from std.benchmark import keep
from std.math import inf, isnan
from std.memory import bitcast
from std.sys import argv
from std.testing import assert_equal
from std.time import perf_counter_ns
from mojj import Expr, Noun, numpy_add, numpy_diff, numpy_divide, numpy_multiply, numpy_subtract


comptime mixed = "(3.0 bind numpy_divide) of ((numpy_multiply bind _0.25) of (2.0 bind numpy_subtract))"
comptime second = "(numpy_divide bind 7.0) of (numpy_diff of (numpy_diff of (numpy_subtract bind 0.125)))"
comptime prior = "(numpy_add bind 0.125) of ((numpy_diff axis _1) of (2.5 bind numpy_add))"
comptime third = "numpy_diff of (numpy_diff of (numpy_diff of (0.5 bind numpy_multiply)))"


def evaluate[source: StringLiteral, planned: Bool](x: Noun) raises -> Noun:
    comptime if planned:
        return Expr[source].monad(x)
    elif source == mixed:
        return numpy_divide(Noun(3.), numpy_multiply(numpy_subtract(Noun(2.), x), Noun(-0.25)))
    elif source == second:
        return numpy_divide(numpy_diff(numpy_diff(numpy_subtract(x, Noun(0.125)))), Noun(7.))
    elif source == prior:
        return numpy_add(numpy_diff(numpy_add(Noun(2.5), x), -1), Noun(0.125))
    else:
        return numpy_diff(numpy_diff(numpy_diff(numpy_multiply(Noun(0.5), x))))


def check[source: StringLiteral](x: Noun) raises:
    var got = evaluate[source, True](x)
    var want = evaluate[source, False](x)
    assert_equal(got.dims(), want.dims())
    assert_equal(got.dtype == want.dtype, True)
    for i in range(len(got.float_values)):
        var a = got.float_values[i]
        var b = want.float_values[i]
        if isnan(b):
            assert_equal(isnan(a), True)
        else:
            assert_equal(bitcast[DType.uint64](a), bitcast[DType.uint64](b))


def measure[source: StringLiteral, planned: Bool](mut x: Noun, reps: Int, block: Int) raises:
    var warm = evaluate[source, planned](x)
    keep(warm.float_values.unsafe_ptr())
    var sink: Float64 = 0.
    var start = perf_counter_ns()
    for rep in range(reps):
        x.float_values[0] = Float64(rep % 23 + 4)
        var y = evaluate[source, planned](x)
        keep(y.float_values.unsafe_ptr())
        sink += y.float_values[0]
    print(source, x.length(), block, planned, reps, perf_counter_ns() - start,
          bitcast[DType.uint64](sink), sep=",")


def trial[source: StringLiteral]() raises:
    var edge = Noun(List[Float64]([
        -0., 0., 1., -1., 1.e16, -1.e16, 5e-324, inf[DType.float64](), 2.,
        bitcast[DType.float64](UInt64(0x7ff8000000001234)),
        bitcast[DType.float64](UInt64(0xfff8000000005678)), -inf[DType.float64](),
    ]))
    check[source](edge)
    edge.set_shape([2, 6])
    check[source](edge)
    for n in [0, 1, 2, 3, 7, 127, 129]:
        var x = List[Float64](capacity=n)
        for i in range(n):
            x.append(Float64((i * 13) % 101 - 32) / 7.)
        check[source](Noun.from_owned_float64(x^))
    if len(argv()) == 1:
        return
    for n in [32, 1024, 8192]:
        var x = List[Float64](capacity=n)
        for i in range(n):
            x.append(Float64((i * 13) % 101 - 32) / 7.)
        var y = Noun.from_owned_float64(x^)
        var reps = max(30, 200000 // n)
        for block in range(7):
            if block % 2:
                measure[source, True](y, reps, block)
                measure[source, False](y, reps, block)
            else:
                measure[source, False](y, reps, block)
                measure[source, True](y, reps, block)


def main() raises:
    print("source,n,block,expr,reps,total_ns,sink")
    trial[mixed]()
    trial[second]()
    trial[prior]()
    trial[third]()
