"""Pair each recipe with its own unoptimized expression in the same binary."""

from std.benchmark import keep
from std.collections import List
from std.math import inf
from std.sys import argv
from std.time import perf_counter_ns

from mojj import Expr, Noun
from test_reference_expr import same


@no_inline
def invoke[phrase: StringLiteral, optimize: Bool](x: Noun) raises -> Noun:
    return Expr[phrase, optimize=optimize].monad(x)


def vary[finite: Bool](mut x: Noun, i: Int, slot: Int):
    # Keep the panel benchmarks inside their finite-vector domain.
    comptime if finite:
        x.float_values[slot] = Float64(i % 17 - 8) / 11.0
        return
    # Change both the classifier result and the sigmoid output across calls.
    x.float_values[slot] = -inf[DType.float64]() if i % 2 == 1 else Float64(i % 17) / 11.0


def sample[phrase: StringLiteral, optimize: Bool, finite: Bool](mut x: Noun, reps: Int, slot: Int) raises -> Float64:
    var start = perf_counter_ns()
    for i in range(reps):
        vary[finite](x, i, slot)
        keep(x.float_values.unsafe_ptr())
        var result = invoke[phrase, optimize](x)
        if result.is_scalar() and result.is_bool():
            keep(result.bool_value)
        elif result.is_scalar() and result.is_float64():
            keep(result.float_value)
        elif result.is_bool():
            keep(result.bool_values.unsafe_ptr())
            keep(result.bool_values[0])
        elif result.is_float64():
            keep(result.float_values.unsafe_ptr())
            keep(result.float_values[0])
        else:
            keep(result.int_value)
    return Float64(perf_counter_ns() - start) / Float64(reps)


def run[phrase: StringLiteral, finite: Bool = False](
    name: String, n: Int, fill: Optional[Float64] = None, *, minimum_reps: Int = 16,
) raises:
    # Vary only the last atom on uniform inputs so any/all must visit every atom.
    var slot = n - 1 if fill else 0
    var values = List[Float64](capacity=n)
    for i in range(n):
        values.append(fill.value() if fill else Float64(i % 53 - 26) / 11.0)
    var x = Noun.from_owned_float64(values^)
    for i in range(34):
        vary[finite](x, i, slot)
        same(invoke[phrase, True](x), invoke[phrase, False](x))
    var reps = max(minimum_reps, 262144 // n)
    for block in range(10):
        var written: Float64
        var compiled: Float64
        if block % 2 == 0:
            written = sample[phrase, False, finite](x, reps, slot)
            compiled = sample[phrase, True, finite](x, reps, slot)
        else:
            compiled = sample[phrase, True, finite](x, reps, slot)
            written = sample[phrase, False, finite](x, reps, slot)
        print(name, n, block, reps, written, compiled, sep=",")


def main() raises:
    var args = argv()
    var reductions = len(args) == 2 and args[1] == "--reductions"
    var panels = len(args) == 2 and args[1] == "--panels"
    if len(args) > 1 and not (reductions or panels):
        raise Error("usage: recipes [--reductions | --panels]")
    print("case,length,block,reps,written_ns,compiled_ns")
    for n in [16, 1024, 65536]:
        if panels:
            run["numpy.sum of halve of (behead plus curtail)", True]("area", n)
            run["numpy.cumsum of halve of (behead plus curtail)", True]("cumulative_area", n)
        elif reductions:
            comptime any_true = "numpy.logical_not of numpy.all of numpy.logical_not"
            comptime all_true = "numpy.logical_not of numpy.any of numpy.logical_not"
            # Early exits take less than one clock tick for a small batch.
            run[any_true]("any_mixed", n, minimum_reps=4096)
            run[any_true]("any_full", n, Float64(0))
            run[all_true]("all_mixed", n, minimum_reps=4096)
            run[all_true]("all_full", n, Float64(1))
            run["numpy.sum of numpy.logical_not of numpy.logical_not"]("count", n)
            run["numpy.sum of numpy.isfinite"]("sum_finite", n)
            run["numpy.sum of (numpy.isinf nor numpy.isnan)"]("sum_finite_fork", n)
            run["numpy.max minus numpy.min"]("ptp", n)
            run["numpy.sqrt of numpy.var"]("std", n)
        else:
            run["numpy.isinf nor numpy.isnan"]("finite", n)
            run["numpy.count_nonzero of (numpy.isinf and numpy.signbit)"]("count_negative_inf", n)
            run["numpy.reciprocal of increment of numpy.exp of numpy.negative"]("expit", n)
