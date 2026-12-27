"""Pair each recipe with its own unoptimized expression in the same binary."""

from std.benchmark import keep
from std.collections import List
from std.math import inf
from std.time import perf_counter_ns

from mojj import Expr, Noun
from test_reference_expr import same


@no_inline
def invoke[phrase: StringLiteral, optimize: Bool](x: Noun) raises -> Noun:
    return Expr[phrase, optimize=optimize].monad(x)


def vary(mut x: Noun, i: Int):
    # Change both the classifier result and the sigmoid output across calls.
    x.float_values[0] = -inf[DType.float64]() if i % 2 == 1 else Float64(i % 17) / 11.0


def sample[phrase: StringLiteral, optimize: Bool](mut x: Noun, reps: Int) raises -> Float64:
    var start = perf_counter_ns()
    for i in range(reps):
        vary(x, i)
        keep(x.float_values.unsafe_ptr())
        var result = invoke[phrase, optimize](x)
        if result.is_bool():
            keep(result.bool_values.unsafe_ptr())
            keep(result.bool_values[0])
        elif result.is_float64():
            keep(result.float_values.unsafe_ptr())
            keep(result.float_values[0])
        else:
            keep(result.int_value)
    return Float64(perf_counter_ns() - start) / Float64(reps)


def run[phrase: StringLiteral](name: String, n: Int) raises:
    var values = List[Float64](capacity=n)
    for i in range(n):
        values.append(Float64(i % 53 - 26) / 11.0)
    var x = Noun.from_owned_float64(values^)
    for i in range(34):
        vary(x, i)
        same(invoke[phrase, True](x), invoke[phrase, False](x))
    var reps = max(16, 262144 // n)
    for block in range(10):
        var written: Float64
        var compiled: Float64
        if block % 2 == 0:
            written = sample[phrase, False](x, reps)
            compiled = sample[phrase, True](x, reps)
        else:
            compiled = sample[phrase, True](x, reps)
            written = sample[phrase, False](x, reps)
        print(name, n, block, reps, written, compiled, sep=",")


def main() raises:
    print("case,length,block,reps,written_ns,compiled_ns")
    for n in [16, 1024, 65536]:
        run["numpy.isinf nor numpy.isnan"]("finite", n)
        run["numpy.count_nonzero of (numpy.isinf and numpy.signbit)"]("count_negative_inf", n)
        run["numpy.reciprocal of increment of numpy.exp of numpy.negative"]("expit", n)
