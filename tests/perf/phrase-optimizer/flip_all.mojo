"""Time the all-axis flip recipe against its reference and native kernel.

Run from the repository root:
    pixi run mojo run --fp-mode contract=off -I src tests/perf/phrase-optimizer/flip_all.mojo

CSV timings include mutation, invocation and result consumption. Construction
and exact Float64 bit checks are untimed; native calls numpy_flip directly.
"""

from std.benchmark import keep
from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

from mojj import Expr, Noun, numpy_flip


comptime FLIP_ALL = "shape reshape (reverse of ravel)"
comptime REFERENCE = 0
comptime OPTIMIZED = 1
comptime NATIVE = 2
comptime MUTATIONS = 17
comptime BLOCKS = 9


@no_inline
def invoke[path: Int](source: Noun) raises -> Noun:
    comptime if path == NATIVE:
        return numpy_flip(source)
    else:
        return Expr[FLIP_ALL, optimize=path == OPTIMIZED].monad(source)


def vary(mut source: Noun, i: Int):
    # The last source atom becomes the first output atom on every path.
    source.float_values[source.length() - 1] = Float64(i % MUTATIONS + 1) / 7.0


def check(actual: Noun, source: Noun) raises:
    assert_true(actual.is_float64())
    assert_equal(actual.dims(), source.dims())
    assert_equal(actual.length(), source.length())
    for j in range(source.length()):
        assert_equal(bitcast[DType.uint64](actual.float_values[j]),
                     bitcast[DType.uint64](source.float_values[source.length() - 1 - j]))


def sample[path: Int](mut source: Noun, reps: Int) raises -> Float64:
    var start = perf_counter_ns()
    for i in range(reps):
        vary(source, i)
        keep(source.float_values.unsafe_ptr())
        var result = invoke[path](source)
        keep(result.float_values.unsafe_ptr())
        keep(bitcast[DType.uint64](result.float_values[0]))
    return Float64(perf_counter_ns() - start) / Float64(reps)


def run(dims: List[Int]) raises:
    var n = 1
    for extent in dims:
        n *= extent
    var values = List[Float64](capacity=n)
    for i in range(n):
        values.append(Float64(i % 53 - 26) / 11.0)
    values[0] = -0.0
    values[1] = 0.0
    values[2] = bitcast[DType.float64](UInt64(0x7ff8000000000011))
    values[3] = bitcast[DType.float64](UInt64(0xfff0000000000042))
    var source = Noun.from_owned_float64(values^).with_shape(dims)
    var previous = UInt64(0)
    for i in range(MUTATIONS):
        vary(source, i)
        check(invoke[REFERENCE](source), source)
        var compiled = invoke[OPTIMIZED](source)
        check(compiled, source)
        check(invoke[NATIVE](source), source)
        var witness = bitcast[DType.uint64](compiled.float_values[0])
        assert_true(witness != previous)
        previous = witness
    # Complete cycles give all three paths exactly the checked input states.
    var reps = MUTATIONS * max(1, 131072 // (n * MUTATIONS))
    for block in range(BLOCKS):
        var written: Float64
        var compiled: Float64
        var native: Float64
        if block % 3 == 0:
            written = sample[REFERENCE](source, reps)
            compiled = sample[OPTIMIZED](source, reps)
            native = sample[NATIVE](source, reps)
        elif block % 3 == 1:
            compiled = sample[OPTIMIZED](source, reps)
            native = sample[NATIVE](source, reps)
            written = sample[REFERENCE](source, reps)
        else:
            native = sample[NATIVE](source, reps)
            written = sample[REFERENCE](source, reps)
            compiled = sample[OPTIMIZED](source, reps)
        print(len(dims), n, block, reps, written, compiled, native, sep=",")


def main() raises:
    print("rank,atoms,block,reps,written_ns,compiled_ns,native_ns")
    for n in [16, 1024, 65536]:
        run([n])
        run([n // 4, 4])
        run([2, n // 8, 4])
        run([2, 2, n // 16, 4])
