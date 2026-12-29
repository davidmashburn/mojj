"""Compare ravel-of-laminate with its recipe and the native ravel word.

Run from the repository root:
    pixi run mojo run --fp-mode contract=off -I src tests/perf/phrase-optimizer/ravel_itemize.mojo

Only non-scalar Int64, Bool and Float64 arrays are timed; the scalar path
deliberately remains generic. CSV rows are raw batches. Timing includes input
mutation, invocation and result consumption. Construction and exact dtype,
shape and Float64-bit checks are untimed. Each method calibrates independently
to 4 ms for a 2 ms sample target, with complete mutation cycles and a fixed cap.
All six method orders occur once per case. No performance claim is assumed.
"""

from std.benchmark import keep
from std.collections import List
from std.memory import bitcast
from std.sys import size_of
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

from mojj import Expr, Noun
from mojj.arrays import RavelAppend
from mojj.nouns import NounDType


comptime RAVEL_ITEMIZE = "ravel of laminate"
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
        return RavelAppend.monad(source)
    else:
        return Expr[RAVEL_ITEMIZE, optimize=path == OPTIMIZED].monad(source)


def vary(mut source: Noun, i: Int):
    var value = i % MUTATIONS
    if source.is_int():
        source.int_values[0] = value - 8
    elif source.is_float64():
        source.float_values[0] = Float64(value - 8) / 7.0
    else:
        # Encode all 17 states, rather than repeatedly timing two Bool states.
        for j in range(BOOL_WITNESS_BITS):
            source.bool_values[j] = (value & (1 << j)) != 0


def witness(source: Noun) -> UInt64:
    if source.is_int():
        return bitcast[DType.uint64](Int64(source.int_values[0]))
    elif source.is_float64():
        return bitcast[DType.uint64](source.float_values[0])
    else:
        var bits = UInt64(0)
        for j in range(BOOL_WITNESS_BITS):
            bits |= UInt64(Int(source.bool_values[j])) << UInt64(j)
        return bits


def keep_storage(source: Noun):
    if source.is_int():
        keep(source.int_values.unsafe_ptr())
    elif source.is_float64():
        keep(source.float_values.unsafe_ptr())
    else:
        keep(source.bool_values.unsafe_ptr())


def check(actual: Noun, source: Noun) raises:
    assert_true(actual.dtype == source.dtype)
    assert_equal(actual.dims(), List[Int]([source.length()]))
    assert_equal(actual.length(), source.length())
    for j in range(source.length()):
        if source.is_int():
            assert_equal(actual.int_values[j], source.int_values[j])
        elif source.is_float64():
            assert_equal(bitcast[DType.uint64](actual.float_values[j]),
                         bitcast[DType.uint64](source.float_values[j]))
        else:
            assert_equal(actual.bool_values[j], source.bool_values[j])


def preflight(source: Noun) raises:
    check(invoke[REFERENCE](source), source)
    check(invoke[OPTIMIZED](source), source)
    check(invoke[NATIVE](source), source)


def measure[path: Int](mut source: Noun, reps: Int) raises -> Int:
    var start = perf_counter_ns()
    for i in range(reps):
        vary(source, i)
        keep_storage(source)
        var result = invoke[path](source)
        keep_storage(result)
        keep(witness(result))
    return Int(perf_counter_ns() - start)


def calibrate[path: Int](mut source: Noun) raises -> Int:
    var reps = MUTATIONS
    while True:
        var elapsed = measure[path](source, reps)
        if elapsed >= TARGET_NS * 2 or reps == MAX_REPS:
            return reps
        reps = min(MAX_REPS, reps * 2)


def sample[path: Int](
    mut source: Noun, shape: String, block: Int, order: Int, mut reps: Int,
) raises:
    var elapsed = measure[path](source, reps)
    while elapsed < TARGET_NS and reps < MAX_REPS:
        reps = min(MAX_REPS, reps * 2)
        elapsed = measure[path](source, reps)
    comptime method = "reference" if path == REFERENCE else ("optimized" if path == OPTIMIZED else "native")
    var dtype = "Int64" if source.is_int() else ("Float64" if source.is_float64() else "Bool")
    print(dtype, shape, source.rank, source.length(), block, order, method, reps,
          elapsed, Float64(elapsed) / Float64(reps), elapsed >= TARGET_NS, sep=",")


def run(mut source: Noun) raises:
    assert_true(not source.is_scalar())
    assert_true(source.length() >= BOOL_WITNESS_BITS)
    var dims = source.dims()
    var shape = String(dims[0])
    for axis in range(1, len(dims)):
        shape += "x" + String(dims[axis])
    preflight(source)
    var previous = UInt64(0)
    for i in range(MUTATIONS):
        vary(source, i)
        preflight(source)
        var result = invoke[OPTIMIZED](source)
        var current = witness(result)
        if i > 0:
            assert_true(current != previous)
        previous = current
    var reference_reps = calibrate[REFERENCE](source)
    var optimized_reps = calibrate[OPTIMIZED](source)
    var native_reps = calibrate[NATIVE](source)
    for block in range(BLOCKS):
        if block == 0:
            sample[REFERENCE](source, shape, block, 1, reference_reps)
            sample[OPTIMIZED](source, shape, block, 2, optimized_reps)
            sample[NATIVE](source, shape, block, 3, native_reps)
        elif block == 1:
            sample[OPTIMIZED](source, shape, block, 1, optimized_reps)
            sample[NATIVE](source, shape, block, 2, native_reps)
            sample[REFERENCE](source, shape, block, 3, reference_reps)
        elif block == 2:
            sample[NATIVE](source, shape, block, 1, native_reps)
            sample[REFERENCE](source, shape, block, 2, reference_reps)
            sample[OPTIMIZED](source, shape, block, 3, optimized_reps)
        elif block == 3:
            sample[NATIVE](source, shape, block, 1, native_reps)
            sample[OPTIMIZED](source, shape, block, 2, optimized_reps)
            sample[REFERENCE](source, shape, block, 3, reference_reps)
        elif block == 4:
            sample[OPTIMIZED](source, shape, block, 1, optimized_reps)
            sample[REFERENCE](source, shape, block, 2, reference_reps)
            sample[NATIVE](source, shape, block, 3, native_reps)
        else:
            sample[REFERENCE](source, shape, block, 1, reference_reps)
            sample[NATIVE](source, shape, block, 2, native_reps)
            sample[OPTIMIZED](source, shape, block, 3, optimized_reps)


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
    print("dtype,shape,rank,atoms,block,order,method,reps,elapsed_ns,ns_per_call,target_met")
    for dtype in [NounDType.INT, NounDType.BOOL, NounDType.FLOAT64]:
        # Empty arrays get semantic checks without indexing a timing witness.
        preflight(make_source(dtype, [2, 0, 3]))
        for dims in [
            List[Int]([16]), List[Int]([32, 32]),
            List[Int]([4096, 4]), List[Int]([16384, 4]),
            List[Int]([4, 32, 32]),
        ]:
            var source = make_source(dtype, dims)
            run(source)
