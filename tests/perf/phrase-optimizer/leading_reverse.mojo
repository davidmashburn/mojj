"""Compare the written leading-axis reverse recipe with native reverse.

Run from the repository root:
    pixi run mojo run --fp-mode contract=off -I src tests/perf/phrase-optimizer/leading_reverse.mojo

CSV rows are raw batches, including scalar and empty cases. Timing includes
input mutation, invocation and result consumption; empty inputs cannot vary.
Construction and independent shape/dtype/atom-bit checks are untimed. Each
method calibrates independently to 4 ms for a 2 ms sample target, with complete
mutation cycles and a fixed repetition cap. All six method orders occur once
per case. Small Bool inputs use all representable states (up to five bits).
No runtime or performance result is assumed before executing this benchmark.
"""

from std.benchmark import keep
from std.collections import List
from std.memory import bitcast
from std.sys import size_of
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

from mojj import Expr, Noun
from mojj.arrays import ReverseRotate
from mojj.nouns import NounDType


comptime RECIPE = "shape reshape ((ravel of iota of ((negate of tally) append (behead of shape))) gather ravel)"
comptime REFERENCE = 0
comptime OPTIMIZED = 1
comptime NATIVE = 2
comptime MUTATIONS = 17
comptime BOOL_WITNESS_BITS = 5
comptime BLOCKS = 6
comptime TARGET_NS = 2_000_000
comptime MAX_REPS = MUTATIONS * 4096


@no_inline
def invoke[path: Int](source: Noun) raises -> Noun:
    comptime if path == NATIVE:
        return ReverseRotate.monad(source)
    else:
        return Expr[RECIPE, optimize=path == OPTIMIZED].monad(source)


def atom_bits(source: Noun, j: Int) -> UInt64:
    if source.is_int():
        var value = source.int_value if source.is_scalar() else source.int_values[j]
        return bitcast[DType.uint64](Int64(value))
    elif source.is_float64():
        var value = source.float_value if source.is_scalar() else source.float_values[j]
        return bitcast[DType.uint64](value)
    return UInt64(Int(source.bool_value if source.is_scalar() else source.bool_values[j]))


def vary(mut source: Noun, i: Int, width: Int, states: Int):
    var n = source.length()
    if n == 0:
        return
    var value = i % states
    if source.is_scalar():
        if source.is_int():
            source.int_value = value - 8
        elif source.is_float64():
            source.float_value = Float64(value - 8) / 7.0
        else:
            source.bool_value = value != 0
    elif source.is_int():
        source.int_values[n - width] = value - 8
    elif source.is_float64():
        source.float_values[n - width] = Float64(value - 8) / 7.0
    else:
        for j in range(min(n, BOOL_WITNESS_BITS)):
            # These input atoms become output atoms 0..4, across row boundaries.
            var k = n - width - (j // width) * width + j % width
            source.bool_values[k] = (value & (1 << j)) != 0


def witness(source: Noun) -> UInt64:
    if source.length() == 0:
        return 0
    if not source.is_bool():
        return atom_bits(source, 0)
    var bits = UInt64(0)
    for j in range(min(source.length(), BOOL_WITNESS_BITS)):
        bits |= atom_bits(source, j) << UInt64(j)
    return bits


def keep_storage(source: Noun):
    keep(source.rank)
    keep(source.length())
    if source.is_scalar():
        keep(atom_bits(source, 0))
    elif source.is_int():
        keep(source.int_values.unsafe_ptr())
    elif source.is_float64():
        keep(source.float_values.unsafe_ptr())
    else:
        keep(source.bool_values.unsafe_ptr())


def check(actual: Noun, source: Noun, width: Int) raises:
    assert_true(actual.dtype == source.dtype)
    assert_equal(actual.dims(), source.dims())
    assert_equal(actual.length(), source.length())
    for j in range(source.length()):
        # An independent flat-address oracle: reverse rows, retain row offsets.
        var k = 0 if source.is_scalar() else (
            source.length() - width - (j // width) * width + j % width
        )
        assert_equal(atom_bits(actual, j), atom_bits(source, k))


def preflight(source: Noun, width: Int) raises -> UInt64:
    check(invoke[REFERENCE](source), source, width)
    var compiled = invoke[OPTIMIZED](source)
    check(compiled, source, width)
    check(invoke[NATIVE](source), source, width)
    return witness(compiled)


def measure[path: Int](mut source: Noun, width: Int, states: Int, reps: Int) raises -> Int:
    var start = perf_counter_ns()
    for i in range(reps):
        vary(source, i, width, states)
        keep_storage(source)
        var result = invoke[path](source)
        keep_storage(result)
        keep(witness(result))
    return Int(perf_counter_ns() - start)


def calibrate[path: Int](mut source: Noun, width: Int, states: Int) raises -> Int:
    var reps = states
    while True:
        var elapsed = measure[path](source, width, states, reps)
        if elapsed >= TARGET_NS * 2 or reps == MAX_REPS:
            return reps
        reps = min(MAX_REPS, reps * 2)


def sample[path: Int](
    mut source: Noun, shape: String, width: Int, states: Int,
    block: Int, order: Int, mut reps: Int,
) raises:
    var elapsed = measure[path](source, width, states, reps)
    while elapsed < TARGET_NS and reps < MAX_REPS:
        reps = min(MAX_REPS, reps * 2)
        elapsed = measure[path](source, width, states, reps)
    comptime method = "reference" if path == REFERENCE else ("optimized" if path == OPTIMIZED else "native")
    var dtype = "Int64" if source.is_int() else ("Float64" if source.is_float64() else "Bool")
    print(dtype, shape, source.rank, source.length(), width, states, block, order,
          method, reps, elapsed, Float64(elapsed) / Float64(reps), elapsed >= TARGET_NS, sep=",")


def run(mut source: Noun) raises:
    var dims = source.dims()
    var shape = String("scalar")
    if len(dims) > 0:
        shape = String(dims[0])
        for axis in range(1, len(dims)):
            shape += "x" + String(dims[axis])
    var width = 1
    for axis in range(1, len(dims)):
        width *= dims[axis]
    var states = MUTATIONS
    if source.length() == 0:
        states = 1
    elif source.is_bool():
        states = 1 << min(source.length(), BOOL_WITNESS_BITS)
    _ = preflight(source, width)
    var previous = UInt64(0)
    for i in range(states):
        vary(source, i, width, states)
        var current = preflight(source, width)
        if i > 0:
            assert_true(current != previous)
        previous = current
    var reference_reps = calibrate[REFERENCE](source, width, states)
    var optimized_reps = calibrate[OPTIMIZED](source, width, states)
    var native_reps = calibrate[NATIVE](source, width, states)
    # The first three orders are cyclic; the next three are their reverses.
    for block in range(BLOCKS):
        var first = block % 3
        var step = 1 if block < 3 else 2
        for order in range(3):
            var path = (first + order * step) % 3
            if path == REFERENCE:
                sample[REFERENCE](source, shape, width, states, block, order + 1, reference_reps)
            elif path == OPTIMIZED:
                sample[OPTIMIZED](source, shape, width, states, block, order + 1, optimized_reps)
            else:
                sample[NATIVE](source, shape, width, states, block, order + 1, native_reps)


def make_source(dtype: NounDType, dims: List[Int]) raises -> Noun:
    var n = 1
    for extent in dims:
        n *= extent
    if dtype == NounDType.INT:
        var values = List[Int](capacity=n)
        for i in range(n):
            values.append(i % 53 - 26)
        if n >= 3:
            values[1] = Int.MIN
            values[2] = Int.MAX
        return Noun(values).with_shape(dims)
    elif dtype == NounDType.BOOL:
        var values = List[Bool](capacity=n)
        for i in range(n):
            values.append(i % 3 == 0)
        return Noun(values).with_shape(dims)
    else:
        var values = List[Float64](capacity=n)
        for i in range(n):
            values.append(Float64(i % 53 - 26) / 11.0)
        var special: List[UInt64] = [
            0x8000000000000000, 0x0000000000000000,
            0x0000000000000001, 0x8000000000000001,
            0x0010000000000000, 0x7fefffffffffffff,
            0x7ff0000000000000, 0xfff0000000000000,
            0x7ff8000000000011, 0xfff8000000000042,
            0x7ff0000000000017, 0xfff0000000000043,
        ]
        for i in range(min(n, len(special))):
            values[i] = bitcast[DType.float64](special[i])
        return Noun.from_owned_float64(values^).with_shape(dims)


def main() raises:
    comptime assert size_of[Int]() == size_of[Int64]()
    var patterns: List[UInt64] = [
        0x7ff0000000000017, 0xfff8000000000042, 0x0000000000000001,
    ]
    for bits in patterns:
        _ = preflight(Noun(bitcast[DType.float64](bits)), 1)
    print("dtype,shape,rank,atoms,row_width,mutation_states,block,order,method,reps,elapsed_ns,ns_per_call,target_met")
    for dtype in [NounDType.INT, NounDType.BOOL, NounDType.FLOAT64]:
        for dims in [
            List[Int](), List[Int]([0]), List[Int]([0, 7]), List[Int]([5, 0]),
            List[Int]([2, 0, 3]), List[Int]([2, 3, 0]),
            List[Int]([1]), List[Int]([2]), List[Int]([5]),
            List[Int]([2, 3]), List[Int]([3, 2]),
            List[Int]([1, 3, 4]), List[Int]([3, 1, 4]), List[Int]([3, 4, 1]),
            List[Int]([32768]), List[Int]([8192, 4]), List[Int]([1024, 32]),
            List[Int]([32, 1024]), List[Int]([2, 16384]), List[Int]([1, 32768]),
            List[Int]([8, 32, 128]), List[Int]([2, 4, 32, 128]),
        ]:
            var source = make_source(dtype, dims)
            run(source)
