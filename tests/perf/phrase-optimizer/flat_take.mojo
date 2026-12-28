"""Time flat gather versus its numpy.take recipe on dense Float64 matrices.

CSV timings include mutation, the public Expr call, and result consumption.
Construction and bit-exact checks are untimed. Run from the Mojj repository root.
"""

from std.benchmark import keep
from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

from mojj import Expr, Noun


comptime FLAT_TAKE = "right gather (ravel of left)"
comptime MUTATION_VALUES = 17
comptime MUTATIONS = 2 * MUTATION_VALUES
comptime WITNESS = 4


@no_inline
def invoke[optimize: Bool](left: Noun, right: Noun) raises -> Noun:
    return Expr[FLAT_TAKE, optimize=optimize].dyad(left, right)


def vary(mut left: Noun, mut right: Noun, i: Int):
    left.float_values[WITNESS] = Float64(i % MUTATION_VALUES + 1) / 7.0
    # Equivalent signed controls retain the full permutation in that case.
    right.int_values[0] = WITNESS if i % 2 == 0 else WITNESS - left.length()


def check(result: Noun, left: Noun, right: Noun) raises:
    assert_true(result.is_float64())
    assert_equal(result.dims(), right.dims())
    assert_equal(result.length(), right.length())
    for j in range(right.length()):
        var index = right.int_values[j]
        if index < 0:
            index += left.length()
        assert_equal(bitcast[DType.uint64](result.float_values[j]),
                     bitcast[DType.uint64](left.float_values[index]))


def sample[optimize: Bool](mut left: Noun, mut right: Noun, reps: Int) raises -> Float64:
    var start = perf_counter_ns()
    for i in range(reps):
        vary(left, right, i)
        keep(left.float_values.unsafe_ptr())
        keep(right.int_values.unsafe_ptr())
        var result = invoke[optimize](left, right)
        keep(result.float_values.unsafe_ptr())
        keep(bitcast[DType.uint64](result.float_values[0]))
    return Float64(perf_counter_ns() - start) / Float64(reps)


def run[permutation: Bool](side: Int) raises:
    var n = side * side
    var values = List[Float64](capacity=n)
    for i in range(n):
        values.append(Float64(i % 53 - 26) / 11.0)
    values[0] = -0.0
    values[1] = 0.0
    values[2] = bitcast[DType.float64](UInt64(0x7ff8000000000011))
    values[3] = bitcast[DType.float64](UInt64(0xfff0000000000042))
    var left = Noun.from_owned_float64(values^).with_shape([side, side])
    var queries = List[Int]()
    comptime if permutation:
        for j in range(n):
            # The odd multiplier permutes every power-of-two length here.
            var index = (17 * j + WITNESS) % n
            queries.append(index if j % 2 == 0 else index - n)
    else:
        # The fixed entries select both zeros and both NaN payloads each time.
        queries = [WITNESS, 0, 1, 2, 3 - n, n - 1, -n, -1]
    var right = Noun(queries)
    var previous = UInt64(0)
    for i in range(MUTATIONS):
        vary(left, right, i)
        var written = invoke[False](left, right)
        var compiled = invoke[True](left, right)
        check(written, left, right)
        check(compiled, left, right)
        check(Expr["numpy.take", optimize=False].dyad(left, right), left, right)
        var witness = bitcast[DType.uint64](compiled.float_values[0])
        # Guard against a mutation that does not affect the consumed result.
        assert_true(witness != previous)
        previous = witness
    # Each path receives identical complete cycles of all 34 input states.
    var reps = MUTATIONS * max(8, 524288 // (n * MUTATIONS))
    for block in range(10):
        var written: Float64
        var compiled: Float64
        if block % 2 == 0:
            written = sample[False](left, right, reps)
            compiled = sample[True](left, right, reps)
        else:
            compiled = sample[True](left, right, reps)
            written = sample[False](left, right, reps)
        print("permutation" if permutation else "queries", side, side, right.length(),
              block, reps, written, compiled, sep=",")


def main() raises:
    print("case,rows,cols,keys,block,reps,written_ns,compiled_ns")
    for side in [4, 32, 256]:
        run[False](side)
        run[True](side)
