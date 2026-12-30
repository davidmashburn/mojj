"""Bounded, storage-checked timings of exact stitch and laminate bodies.

See README.md for commands and measurements. Input creation,
full-storage preflight checks, and printing are untimed. Timed batches include
left-input mutation, invocation, output consumption, and output destruction.
Each path calibrates independently to 4 ms for a 2 ms sample target. Complete
mutation cycles, a fixed repetition cap, and all six method orders are used.
Only nonempty owned nouns are timed. Small empty cases are checked separately.
"""

from std.benchmark import keep
from std.collections import List
from std.memory import bitcast
from std.sys import size_of
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

import mojj as jj
from mojj.arrays import Laminate, Stitch
from mojj.nouns import NounDType


comptime STITCH_BODY = "append rank _1"
comptime LAMINATE_BODY = "append bind ((((reshape bind 1) of (0 bind less) of tally of shape) append shape) reshape ravel)"
comptime MUTATIONS = 17
comptime BLOCKS = 6
comptime TARGET_NS = 2_000_000
comptime MAX_REPS = MUTATIONS * 4096


struct Operation:
    comptime STITCH = 0
    comptime LAMINATE = 1


struct Path:
    comptime REFERENCE = 0
    comptime OPTIMIZED = 1
    comptime NATIVE = 2


@no_inline
def invoke[operation: Int, path: Int](x: jj.Noun, y: jj.Noun) raises -> jj.Noun:
    comptime if path == Path.NATIVE:
        comptime if operation == Operation.STITCH:
            return Stitch.dyad(x, y)
        else:
            return Laminate.dyad(x, y)
    elif operation == Operation.STITCH:
        return jj.Expr[STITCH_BODY, optimize=path == Path.OPTIMIZED].dyad(x, y)
    else:
        return jj.Expr[LAMINATE_BODY, optimize=path == Path.OPTIMIZED].dyad(x, y)


def atom_bits(source: jj.Noun, i: Int) -> UInt64:
    if source.is_int():
        return bitcast[DType.uint64](Int64(source.int_value if source.is_scalar() else source.int_values[i]))
    elif source.is_float64():
        return bitcast[DType.uint64](source.float_value if source.is_scalar() else source.float_values[i])
    return UInt64(Int(source.bool_value if source.is_scalar() else source.bool_values[i]))


def same_storage(actual: jj.Noun, expected: jj.Noun) raises:
    # Include inactive scalar slots and buffers, not just logical atoms.
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.rank, expected.rank)
    assert_equal(actual._dimensions, expected._dimensions)
    assert_equal(actual.int_value, expected.int_value)
    assert_equal(bitcast[DType.uint64](actual.float_value), bitcast[DType.uint64](expected.float_value))
    assert_equal(actual.bool_value, expected.bool_value)
    assert_equal(actual.int_values, expected.int_values)
    assert_equal(actual.bool_values, expected.bool_values)
    assert_equal(len(actual.float_values), len(expected.float_values))
    for i in range(len(actual.float_values)):
        assert_equal(bitcast[DType.uint64](actual.float_values[i]), bitcast[DType.uint64](expected.float_values[i]))


def preflight[operation: Int](x: jj.Noun, y: jj.Noun) raises -> UInt64:
    var expected = invoke[operation, Path.NATIVE](x, y)
    same_storage(invoke[operation, Path.REFERENCE](x, y), expected)
    var actual = invoke[operation, Path.OPTIMIZED](x, y)
    same_storage(actual, expected)
    return atom_bits(actual, 0) if actual.length() else UInt64(0)


def preflight_both(x: jj.Noun, y: jj.Noun) raises:
    _ = preflight[Operation.STITCH](x, y)
    _ = preflight[Operation.LAMINATE](x, y)


def vary(mut source: jj.Noun, i: Int):
    # The first output atom is always this first left atom in timed cases.
    if source.is_int():
        var value = i % MUTATIONS - 8
        if source.is_scalar():
            source.int_value = value
        else:
            source.int_values[0] = value
    elif source.is_float64():
        var value = Float64(i % MUTATIONS - 8) / 7.0
        if source.is_scalar():
            source.float_value = value
        else:
            source.float_values[0] = value
    else:
        var value = i % 2 == 0
        if source.is_scalar():
            source.bool_value = value
        else:
            source.bool_values[0] = value


def keep_storage(source: jj.Noun):
    if source.is_scalar():
        keep(atom_bits(source, 0))
    elif source.is_int():
        keep(source.int_values.unsafe_ptr())
    elif source.is_float64():
        keep(source.float_values.unsafe_ptr())
    else:
        keep(source.bool_values.unsafe_ptr())


def measure[operation: Int, path: Int](mut x: jj.Noun, y: jj.Noun, reps: Int) raises -> Int:
    var start = perf_counter_ns()
    for i in range(reps):
        vary(x, i)
        keep_storage(x)
        keep_storage(y)
        var result = invoke[operation, path](x, y)
        keep_storage(result)
        keep(atom_bits(result, 0))
    return Int(perf_counter_ns() - start)


def calibrate[operation: Int, path: Int](mut x: jj.Noun, y: jj.Noun, states: Int) raises -> Int:
    var reps = states
    while True:
        var elapsed = measure[operation, path](x, y, reps)
        if elapsed >= TARGET_NS * 2 or reps == MAX_REPS:
            return reps
        reps = min(MAX_REPS, reps * 2)


def dtype_name(source: jj.Noun) -> String:
    return "Int64" if source.is_int() else ("Float64" if source.is_float64() else "Bool")


def shape_name(source: jj.Noun) -> String:
    if source.is_scalar():
        return "scalar"
    var dims = source.dims()
    var name = String(dims[0])
    for i in range(1, len(dims)):
        name += "x" + String(dims[i])
    return name^


def sample[operation: Int, path: Int](
    mut x: jj.Noun, y: jj.Noun, output: jj.Noun, states: Int,
    block: Int, order: Int, mut reps: Int,
) raises:
    var elapsed = measure[operation, path](x, y, reps)
    while elapsed < TARGET_NS and reps < MAX_REPS:
        reps = min(MAX_REPS, reps * 2)
        elapsed = measure[operation, path](x, y, reps)
    comptime word = "stitch" if operation == Operation.STITCH else "laminate"
    comptime method = "reference" if path == Path.REFERENCE else ("optimized" if path == Path.OPTIMIZED else "native")
    print(word, dtype_name(x), dtype_name(y), dtype_name(output),
          shape_name(x), shape_name(y), shape_name(output),
          x.length(), y.length(), output.length(), states, block, order,
          method, reps, elapsed, Float64(elapsed) / Float64(reps),
          elapsed >= TARGET_NS, sep=",")


def run[operation: Int](mut x: jj.Noun, y: jj.Noun) raises:
    assert_true(x.length() > 0 and y.length() > 0)
    var output = invoke[operation, Path.NATIVE](x, y)
    _ = preflight[operation](x, y)
    var states = 2 if x.is_bool() else MUTATIONS
    var first = UInt64(0)
    var previous = UInt64(0)
    for i in range(states):
        vary(x, i)
        var current = preflight[operation](x, y)
        if i == 0:
            first = current
        else:
            assert_true(current != previous)
        previous = current
    assert_true(first != previous)  # Including the mutation-cycle wrap.
    var reference_reps = calibrate[operation, Path.REFERENCE](x, y, states)
    var optimized_reps = calibrate[operation, Path.OPTIMIZED](x, y, states)
    var native_reps = calibrate[operation, Path.NATIVE](x, y, states)
    for block in range(BLOCKS):
        var first_path = block % 3
        var step = 1 if block < 3 else 2
        for order in range(3):
            var path = (first_path + order * step) % 3
            if path == Path.REFERENCE:
                sample[operation, Path.REFERENCE](x, y, output, states, block, order + 1, reference_reps)
            elif path == Path.OPTIMIZED:
                sample[operation, Path.OPTIMIZED](x, y, output, states, block, order + 1, optimized_reps)
            else:
                sample[operation, Path.NATIVE](x, y, output, states, block, order + 1, native_reps)


def make_source(dtype: NounDType, dims: List[Int], salt: Int = 0) raises -> jj.Noun:
    var n = 1
    for extent in dims:
        n *= extent
    if dtype == NounDType.INT:
        var values = List[Int](capacity=n)
        for i in range(n):
            values.append((i + salt) % 53 - 26)
        var special: List[Int] = [Int.MIN, Int.MAX, 9007199254740993, -9007199254740993]
        for i in range(min(max(0, n - 1), len(special))):
            values[i + 1] = special[i]
        return jj.Noun(values).with_shape(dims)
    elif dtype == NounDType.BOOL:
        var values = List[Bool](capacity=n)
        for i in range(n):
            values.append((i + salt) % 3 == 0)
        return jj.Noun(values).with_shape(dims)
    else:
        var values = List[Float64](capacity=n)
        for i in range(n):
            values.append(Float64((i + salt) % 53 - 26) / 11.0)
        var special: List[UInt64] = [
            0x0000000000000000, 0x8000000000000000,
            0x0000000000000001, 0x8000000000000001,
            0x0010000000000000, 0x7fefffffffffffff,
            0x7ff0000000000000, 0xfff0000000000000,
            0x7ff8000000000011, 0xfff8000000000042,
            0x7ff0000000000017, 0xfff0000000000043,
        ]
        for i in range(min(max(0, n - 1), len(special))):
            values[i + 1] = bitcast[DType.float64](special[(i + salt) % len(special)])
        return jj.Noun.from_owned_float64(values^).with_shape(dims)


def run_pair(left: NounDType, right: NounDType, left_dims: List[Int], right_dims: List[Int]) raises:
    var x = make_source(left, left_dims)
    var y = make_source(right, right_dims, 19)
    run[Operation.STITCH](x, y)
    run[Operation.LAMINATE](x, y)


def diagnostic[path: Int](x: jj.Noun, y: jj.Noun) -> String:
    try:
        _ = invoke[Operation.STITCH, path](x, y)
    except error:
        return String(error)
    return ""


def controls() raises:
    for left in [NounDType.INT, NounDType.FLOAT64, NounDType.BOOL]:
        for right in [NounDType.INT, NounDType.FLOAT64, NounDType.BOOL]:
            var scalar = make_source(right, List[Int](), 19)
            var array = make_source(left, [2, 3])
            preflight_both(array, scalar)
            preflight_both(scalar, array)
            preflight_both(make_source(left, List[Int]()), scalar)
            preflight_both(make_source(left, [2, 2, 1]), make_source(right, [2, 1, 2], 19))
            for dims in [List[Int]([0]), List[Int]([0, 2]), List[Int]([2, 0]), List[Int]([2, 0, 3])]:
                var x = make_source(left, dims)
                var y = make_source(right, dims, 19)
                assert_equal(x.length(), 0)
                # Empty stitch inputs are outside the nonempty substitution
                # region. These small prototypes are safe in the source path.
                preflight_both(x, y)
                preflight_both(x, scalar)
                preflight_both(scalar, x)
        # A mismatched empty frame must retain the written rank diagnostic;
        # native stitch has a different error and is deliberately not called.
        var empty = make_source(left, [0, 2])
        var one_row = make_source(left, [1, 2])
        var message = diagnostic[Path.REFERENCE](empty, one_row)
        assert_equal(message, "rank frame agreement failed")
        assert_equal(diagnostic[Path.OPTIMIZED](empty, one_row), message)
    var array = make_source(NounDType.FLOAT64, [2, 3])
    for bits in [UInt64(0x8000000000000000), UInt64(0x7ff8000000000011), UInt64(0xfff0000000000043)]:
        var scalar = jj.Noun(bitcast[DType.float64](bits))
        preflight_both(scalar, array)
        preflight_both(array, scalar)


def main() raises:
    comptime assert size_of[Int]() == size_of[Int64]()
    assert_equal(jj.Expr[STITCH_BODY].describe(), jj.Expr[STITCH_BODY, optimize=False].describe())
    assert_equal(jj.Expr[LAMINATE_BODY].describe(), jj.Expr[LAMINATE_BODY, optimize=False].describe())
    controls()
    print("operation,left_dtype,right_dtype,output_dtype,left_shape,right_shape,output_shape,left_atoms,right_atoms,output_atoms,mutation_states,block,order,method,reps,elapsed_ns,ns_per_call,target_met")
    for left in [NounDType.INT, NounDType.FLOAT64, NounDType.BOOL]:
        for right in [NounDType.INT, NounDType.FLOAT64, NounDType.BOOL]:
            run_pair(left, right, [16], [16])
            if left != right:
                continue
            run_pair(left, right, [32, 32], [32, 32])
            run_pair(left, right, [64, 256], [64, 256])
            run_pair(left, right, [4, 2, 3], [4, 3, 2])
            run_pair(left, right, [4], [4, 2, 3])
            run_pair(left, right, List[Int](), [8, 8])
            run_pair(left, right, [8, 8], List[Int]())
            run_pair(left, right, List[Int](), List[Int]())
