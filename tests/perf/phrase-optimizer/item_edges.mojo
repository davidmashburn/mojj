"""Paired head/tail body timings, with native words as untimed checks.

Run from the repository root:
    pixi run mojo run --fp-mode contract=off -I src tests/perf/phrase-optimizer/item_edges.mojo

CSV rows contain raw reference/optimized pairs in alternating order. Both
receive the same complete mutation cycles and repetition count. Calibration
targets 4 ms per mode. Batches below 2 ms grow together up to a fixed cap.
Timing includes mutation, invocation, and result consumption. Construction
and independent dtype/shape/atom-bit checks of all three paths are untimed.
Empty inputs have one immutable state. No performance result is assumed.
"""

from std.benchmark import keep
from std.collections import List
from std.memory import bitcast
from std.sys import size_of
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

from mojj import Expr, Noun
from mojj.arrays import Head, Tail
from mojj.nouns import NounDType


comptime HEAD_BODY = "(0 bind gather) of (1 bind take)"
comptime TAIL_BODY = "(0 bind gather) of (_1 bind take)"
comptime MUTATIONS = 17
comptime BLOCKS = 6
comptime TARGET_NS = 2_000_000
comptime MAX_REPS = MUTATIONS * 16384


@no_inline
def invoke[optimize: Bool](source: Noun, tail: Bool) raises -> Noun:
    # Runtime dtype, shape, and edge selection need only four Expr instances.
    if tail:
        return Expr[TAIL_BODY, optimize=optimize].monad(source)
    return Expr[HEAD_BODY, optimize=optimize].monad(source)


def atom_bits(source: Noun, j: Int) -> UInt64:
    if source.is_int():
        return bitcast[DType.uint64](Int64(
            source.int_value if source.is_scalar() else source.int_values[j]
        ))
    return bitcast[DType.uint64](
        source.float_value if source.is_scalar() else source.float_values[j]
    )


def vary(mut source: Noun, offset: Int, bits: UInt64):
    if source.length() == 0:
        return
    if source.is_int():
        var value = Int(bitcast[DType.int64](bits))
        if source.is_scalar():
            source.int_value = value
        else:
            source.int_values[offset] = value
    else:
        var value = bitcast[DType.float64](bits)
        if source.is_scalar():
            source.float_value = value
        else:
            source.float_values[offset] = value


def keep_storage(source: Noun):
    keep(source.rank)
    keep(source.length())
    if source.is_scalar():
        keep(atom_bits(source, 0))
    elif source.is_int():
        keep(source.int_values.unsafe_ptr())
    else:
        keep(source.float_values.unsafe_ptr())


def check(actual: Noun, source: Noun, dims: List[Int], offset: Int) raises:
    assert_true(actual.dtype == source.dtype)
    assert_equal(actual.rank, len(dims))
    assert_equal(actual.dims(), dims)
    var width = 1
    for extent in dims:
        width *= extent
    assert_equal(actual.length(), width)
    for j in range(width):
        # Empty leading axes produce a zero-filled item; empty items stay empty.
        var expected = UInt64(0) if source.length() == 0 else atom_bits(source, offset + j)
        assert_equal(atom_bits(actual, j), expected)


def preflight(source: Noun, tail: Bool, dims: List[Int], offset: Int) raises -> UInt64:
    check(invoke[False](source, tail), source, dims, offset)
    var compiled = invoke[True](source, tail)
    check(compiled, source, dims, offset)
    check(Tail.monad(source) if tail else Head.monad(source), source, dims, offset)
    return UInt64(0) if compiled.length() == 0 else atom_bits(compiled, 0)


def measure[optimize: Bool](
    mut source: Noun, tail: Bool, offset: Int, patterns: List[UInt64], reps: Int,
) raises -> Int:
    var states = 1 if source.length() == 0 else len(patterns)
    var start = perf_counter_ns()
    for i in range(reps):
        vary(source, offset, patterns[i % states])
        keep_storage(source)
        var result = invoke[optimize](source, tail)
        keep_storage(result)
        if result.length() > 0:
            keep(atom_bits(result, 0))
    return Int(perf_counter_ns() - start)


def pair(
    mut source: Noun, tail: Bool, offset: Int, patterns: List[UInt64],
    reps: Int, reference_first: Bool,
) raises -> Tuple[Int, Int]:
    if reference_first:
        var reference = measure[False](source, tail, offset, patterns, reps)
        return (reference, measure[True](source, tail, offset, patterns, reps))
    var optimized = measure[True](source, tail, offset, patterns, reps)
    return (measure[False](source, tail, offset, patterns, reps), optimized)


def run(mut source: Noun, tail: Bool, patterns: List[UInt64]) raises:
    var source_dims = source.dims()
    var item_dims = List[Int]()
    var shape = String("scalar")
    if len(source_dims) > 0:
        shape = String(source_dims[0])
        for axis in range(1, len(source_dims)):
            shape += "x" + String(source_dims[axis])
            item_dims.append(source_dims[axis])
    var width = 1
    for extent in item_dims:
        width *= extent
    var offset = source.length() - width if tail and source.length() > 0 else 0
    var states = 1 if source.length() == 0 else len(patterns)
    _ = preflight(source, tail, item_dims, offset)
    for i in range(states):
        vary(source, offset, patterns[i])
        var current = preflight(source, tail, item_dims, offset)
        if source.length() > 0:
            # Every timed mutation changes the first consumed output atom.
            assert_equal(current, patterns[i])
            if i > 0:
                assert_true(current != patterns[i - 1])
    var cap = MAX_REPS
    var reps = states
    while True:
        var elapsed = pair(source, tail, offset, patterns, reps, True)
        if min(elapsed[0], elapsed[1]) >= TARGET_NS * 2 or reps == cap:
            break
        reps = min(cap, reps * 2)
    for block in range(BLOCKS):
        var reference_first = block % 2 == 0
        var elapsed = pair(source, tail, offset, patterns, reps, reference_first)
        while min(elapsed[0], elapsed[1]) < TARGET_NS and reps < cap:
            reps = min(cap, reps * 2)
            elapsed = pair(source, tail, offset, patterns, reps, reference_first)
        print("Int64" if source.is_int() else "Float64", shape,
              "tail" if tail else "head", source.length(), width, states, block,
              "reference" if reference_first else "optimized", reps,
              elapsed[0], elapsed[1], Float64(elapsed[0]) / Float64(reps),
              Float64(elapsed[1]) / Float64(reps),
              elapsed[0] >= TARGET_NS and elapsed[1] >= TARGET_NS, sep=",")


def mutation_patterns(dtype: NounDType) -> List[UInt64]:
    if dtype == NounDType.INT:
        var patterns = List[UInt64]()
        for i in range(MUTATIONS):
            patterns.append(bitcast[DType.uint64](Int64(i - MUTATIONS // 2)))
        patterns[0] = bitcast[DType.uint64](Int64(Int.MIN))
        patterns[MUTATIONS - 1] = bitcast[DType.uint64](Int64(Int.MAX))
        return patterns^
    return List[UInt64]([
        UInt64(0x8000000000000000), UInt64(0x0000000000000000),
        UInt64(0x0000000000000001), UInt64(0x8000000000000001),
        UInt64(0x0010000000000000), UInt64(0x8010000000000000),
        UInt64(0x7fefffffffffffff), UInt64(0xffefffffffffffff),
        UInt64(0x7ff0000000000000), UInt64(0xfff0000000000000),
        UInt64(0x7ff8000000000011), UInt64(0xfff8000000000042),
        UInt64(0x7ff0000000000017), UInt64(0xfff0000000000043),
        UInt64(0x3ff0000000000000), UInt64(0xbff0000000000000), UInt64(0x3fc2492492492492),
    ])


def make_source(dtype: NounDType, dims: List[Int], patterns: List[UInt64]) raises -> Noun:
    var n = 1
    for extent in dims:
        n *= extent
    if dtype == NounDType.INT:
        var values = List[Int](capacity=n)
        for i in range(n):
            values.append(Int(bitcast[DType.int64](patterns[i % len(patterns)])))
        return Noun(values).with_shape(dims)
    var float_values = List[Float64](capacity=n)
    for i in range(n):
        float_values.append(bitcast[DType.float64](patterns[i % len(patterns)]))
    return Noun.from_owned_float64(float_values^).with_shape(dims)


def main() raises:
    comptime assert size_of[Int]() == size_of[Int64]()
    print("dtype,shape,edge,input_atoms,item_atoms,mutation_states,block,first,reps,reference_elapsed_ns,optimized_elapsed_ns,reference_ns_per_call,optimized_ns_per_call,target_met")
    for dtype in [NounDType.INT, NounDType.FLOAT64]:
        var patterns = mutation_patterns(dtype)
        assert_equal(len(patterns), MUTATIONS)
        for dims in [
            List[Int](), List[Int]([1]), List[Int]([17]), List[Int]([4096]),
            List[Int]([0]), List[Int]([0, 7]), List[Int]([5, 0]), List[Int]([2, 0, 3]),
            List[Int]([2, 3]), List[Int]([3, 2]), List[Int]([2, 3, 4]),
            List[Int]([4, 1024]), List[Int]([2, 16384]),
        ]:
            var source = make_source(dtype, dims, patterns)
            run(source, False, patterns)
            run(source, True, patterns)
