"""Time counting versus guarded left insertion, including the ascending scan."""

from std.benchmark import keep
from std.collections import List
from std.time import perf_counter_ns
from mojj import Expr, Noun
from test_reference_expr import same


comptime INSERTION = "(plus insert) of (plus bind 0) of (less insert)"


@no_inline
def invoke[optimize: Bool](rows: Noun, keys: Noun) raises -> Noun:
    return Expr[INSERTION, optimize=optimize].dyad(rows, keys)


def sample[optimize: Bool](rows: Noun, mut keys: Noun, reps: Int) raises -> Float64:
    var start = perf_counter_ns()
    for i in range(reps):
        keys.int_values[0] = i % (rows.length() + 1) - 1
        keep(keys.int_values.unsafe_ptr())
        var result = invoke[optimize](rows, keys)
        keep(result.int_values.unsafe_ptr())
        keep(result.int_values[0])
    return Float64(perf_counter_ns() - start) / Float64(reps)


def run(n: Int, m: Int) raises:
    var values = List[Int](capacity=n)
    var queries = List[Int](capacity=m)
    for i in range(n):
        values.append(i // 2)
    for j in range(m):
        queries.append((j * 17) % n - 1)
    var rows = Noun(values)
    var keys = Noun(queries)
    var reps = max(8, 16384 // (n * m))
    for i in range(min(reps, n + 1)):
        keys.int_values[0] = i - 1
        same(invoke[False](rows, keys), invoke[True](rows, keys))
    for block in range(10):
        var written: Float64
        var compiled: Float64
        if block % 2 == 0:
            written = sample[False](rows, keys, reps)
            compiled = sample[True](rows, keys, reps)
        else:
            compiled = sample[True](rows, keys, reps)
            written = sample[False](rows, keys, reps)
        print(n, m, block, reps, written, compiled, sep=",")


def main() raises:
    print("rows,keys,block,reps,written_ns,compiled_ns")
    run(8, 8)
    run(128, 1)
    run(128, 8)
    run(128, 128)
