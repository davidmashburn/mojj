"""Compare written multiply-reflex, its recipe, and the direct native word.

Run from the Mojj repository root (Mojo 1.1.0, contraction disabled):
    pixi run mojo run --fp-mode contract=off -I src tests/perf/phrase-optimizer/multiply_reflex.mojo

Raw CSV batches include input mutation, invocation, output consumption and
output destruction. Construction, preflight checks and printing are untimed.
Each path calibrates independently to 4 ms for a 2 ms sample target, using
complete mutation cycles and a fixed repetition cap. Six blocks cover all
method orders. Empty and scalar cases are checked without timing. Bool's
native control is numpy_multiply(y, y); numpy_square is never called on Bool.
"""

from std.benchmark import keep
from std.collections import List
from std.memory import bitcast
from std.sys import size_of
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

import mojj as jj
from mojj.nouns import NounDType
from mojj.strings import _Verb


comptime RECIPE = "numpy.multiply reflex"
comptime REFERENCE = 0
comptime OPTIMIZED = 1
comptime NATIVE = 2
comptime MUTATIONS = 17
comptime BLOCKS = 6
comptime TARGET_NS = 2_000_000
comptime MAX_REPS = MUTATIONS * 65_536


@no_inline
def invoke[path: Int](source: jj.Noun) raises -> jj.Noun:
    comptime if path == NATIVE:
        if source.is_bool():
            return jj.numpy_multiply(source, source)
        return jj.numpy_square(source)
    else:
        return jj.Expr[RECIPE, optimize=path == OPTIMIZED].monad(source)


def atom_bits(source: jj.Noun, j: Int) -> UInt64:
    if source.is_int():
        var value = source.int_value if source.is_scalar() else source.int_values[j]
        return bitcast[DType.uint64](Int64(value))
    elif source.is_float64():
        var value = source.float_value if source.is_scalar() else source.float_values[j]
        return bitcast[DType.uint64](value)
    return UInt64(Int(source.bool_value if source.is_scalar() else source.bool_values[j]))


def check(actual: jj.Noun, source: jj.Noun) raises:
    assert_true(actual.dtype == source.dtype)
    assert_equal(actual.dims(), source.dims())
    assert_equal(actual.length(), source.length())
    for j in range(source.length()):
        var expected: UInt64
        if source.is_int():
            # Unsigned multiplication specifies the modulo-2**64 atom bits.
            var value = atom_bits(source, j)
            expected = value * value
        elif source.is_float64():
            var value = source.float_value if source.is_scalar() else source.float_values[j]
            expected = bitcast[DType.uint64](value * value)
        else:
            # Self-AND preserves Bool dtype and every atom, including empties.
            expected = atom_bits(source, j)
        assert_equal(atom_bits(actual, j), expected)


def preflight(source: jj.Noun) raises -> UInt64:
    check(invoke[REFERENCE](source), source)
    var compiled = invoke[OPTIMIZED](source)
    check(compiled, source)
    check(invoke[NATIVE](source), source)
    return atom_bits(compiled, 0) if compiled.length() else UInt64(0)


def vary(mut source: jj.Noun, i: Int):
    # Timed inputs are nonempty arrays. Positive numeric witnesses have
    # distinct squares across every adjacent call, including cycle wrap.
    if source.is_int():
        source.int_values[0] = i % MUTATIONS + 1
    elif source.is_float64():
        source.float_values[0] = Float64(i % MUTATIONS + 1) / 7.0
    else:
        source.bool_values[0] = i % 2 == 0


def keep_storage(source: jj.Noun):
    if source.is_int():
        keep(source.int_values.unsafe_ptr())
    elif source.is_float64():
        keep(source.float_values.unsafe_ptr())
    else:
        keep(source.bool_values.unsafe_ptr())


def measure[path: Int](mut source: jj.Noun, reps: Int) raises -> Int:
    var start = perf_counter_ns()
    for i in range(reps):
        vary(source, i)
        keep_storage(source)
        var result = invoke[path](source)
        keep_storage(result)
        keep(atom_bits(result, 0))
    return Int(perf_counter_ns() - start)


def calibrate[path: Int](mut source: jj.Noun, states: Int) raises -> Int:
    var reps = states
    while True:
        var elapsed = measure[path](source, reps)
        if elapsed >= TARGET_NS * 2 or reps == MAX_REPS:
            return reps
        reps = min(MAX_REPS, reps * 2)


def sample[path: Int](
    mut source: jj.Noun, shape: String, states: Int,
    block: Int, order: Int, mut reps: Int,
) raises:
    var elapsed = measure[path](source, reps)
    while elapsed < TARGET_NS and reps < MAX_REPS:
        reps = min(MAX_REPS, reps * 2)
        elapsed = measure[path](source, reps)
    comptime method = "reference" if path == REFERENCE else ("optimized" if path == OPTIMIZED else "native")
    var dtype = "Int64" if source.is_int() else ("Float64" if source.is_float64() else "Bool")
    var control = "numpy.multiply_self" if source.is_bool() else "numpy.square"
    print(dtype, shape, source.rank, source.length(), states, block, order,
          method, control, reps, elapsed, Float64(elapsed) / Float64(reps),
          elapsed >= TARGET_NS, sep=",")


def run(mut source: jj.Noun) raises:
    var dims = source.dims()
    var shape = String(dims[0])
    for axis in range(1, len(dims)):
        shape += "x" + String(dims[axis])
    var states = 2 if source.is_bool() else MUTATIONS
    _ = preflight(source)
    var previous = UInt64(0)
    for i in range(states):
        vary(source, i)
        var current = preflight(source)
        assert_true(current != previous)
        previous = current
    var reference_reps = calibrate[REFERENCE](source, states)
    var optimized_reps = calibrate[OPTIMIZED](source, states)
    var native_reps = calibrate[NATIVE](source, states)
    # Three cyclic orders followed by their reverses give all permutations.
    for block in range(BLOCKS):
        var first = block % 3
        var step = 1 if block < 3 else 2
        for order in range(3):
            var path = (first + order * step) % 3
            if path == REFERENCE:
                sample[REFERENCE](source, shape, states, block, order + 1, reference_reps)
            elif path == OPTIMIZED:
                sample[OPTIMIZED](source, shape, states, block, order + 1, optimized_reps)
            else:
                sample[NATIVE](source, shape, states, block, order + 1, native_reps)


def make_source(dtype: NounDType, dims: List[Int]) raises -> jj.Noun:
    var n = 1
    for extent in dims:
        n *= extent
    if dtype == NounDType.INT:
        var values = List[Int](capacity=n)
        for i in range(n):
            values.append(i % 53 - 26)
        var special: List[Int] = [
            Int.MIN, Int.MAX, 3_037_000_500, -3_037_000_500,
            4_294_967_295, 4_294_967_296, -1,
        ]
        for i in range(min(max(0, n - 1), len(special))):
            values[i + 1] = special[i]
        return jj.Noun(values).with_shape(dims)
    elif dtype == NounDType.BOOL:
        var values = List[Bool](capacity=n)
        for i in range(n):
            values.append(i % 3 == 0)
        return jj.Noun(values).with_shape(dims)
    else:
        var values = List[Float64](capacity=n)
        for i in range(n):
            values.append(Float64(i % 53 - 26) / 11.0)
        var special: List[UInt64] = [
            0x0000000000000000, 0x8000000000000000,
            0x0000000000000001, 0x8000000000000001,
            0x0010000000000000, 0x8010000000000000,
            0x7fefffffffffffff, 0xffefffffffffffff,
            0x7ff0000000000000, 0xfff0000000000000,
            0x7ff8000000000011, 0xfff8000000000042,
            0x7ff0000000000017, 0xfff0000000000043,
        ]
        for i in range(min(max(0, n - 1), len(special))):
            values[i + 1] = bitcast[DType.float64](special[i])
        return jj.Noun.from_owned_float64(values^).with_shape(dims)


def main() raises:
    comptime assert size_of[Int]() == size_of[Int64]()
    comptime assert _Verb[RECIPE, jj.Expr[RECIPE].ast.root].recipe == 29
    assert_equal(jj.Expr[RECIPE].describe(), jj.Expr[RECIPE, optimize=False].describe())
    # These checks precede the CSV and never enter a timed region.
    for value in [Int.MIN, Int.MAX, 3_037_000_500, -1, 0, 1]:
        _ = preflight(jj.Noun(value))
    for bits in [UInt64(0x8000000000000000), UInt64(0x7ff0000000000017), UInt64(0xfff8000000000042)]:
        _ = preflight(jj.Noun(bitcast[DType.float64](bits)))
    _ = preflight(jj.Noun(False))
    _ = preflight(jj.Noun(True))
    for dtype in [NounDType.INT, NounDType.FLOAT64, NounDType.BOOL]:
        _ = preflight(make_source(dtype, [0]))
        _ = preflight(make_source(dtype, [2, 0, 3]))
    print("dtype,shape,rank,atoms,mutation_states,block,order,method,native_control,reps,elapsed_ns,ns_per_call,target_met")
    for dtype in [NounDType.INT, NounDType.FLOAT64, NounDType.BOOL]:
        for dims in [List[Int]([16]), List[Int]([32, 32]), List[Int]([65_536])]:
            var source = make_source(dtype, dims)
            run(source)
