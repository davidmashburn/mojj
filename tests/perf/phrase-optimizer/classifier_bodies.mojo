"""Compare classifier bodies, optimized phrases, and direct native predicates.

From the Mojj repository root:
    pixi run mojo run --fp-mode contract=off -I src tests/perf/phrase-optimizer/classifier_bodies.mojo
Add --fold for the separate written/optimized infinity-count fold.
Use --signbit for the Float64 sign-bit body, or --signbit --fold for its
three-way sum comparison. The native sum reads a materialized signbit mask.
--check performs preflight only. Existing modes and CSV columns are unchanged.
Each run writes one machine-readable CSV table.

Preflight checks dtype, rank, shape, storage lengths and every output atom
against an independently invoked direct predicate. All timed mutation states
are checked, including signed zeros, extrema, and signed quiet/signaling NaNs.
FP exception flags and external NumPy agreement are outside this check.
Timings include mutation, invocation, consumption and output destruction.
Construction, checks and printing are untimed. Every method uses full mutation
cycles, independent 4 ms calibration, a 2 ms sample target and a fixed cap.
Six blocks cover all three-method permutations. Infinity-fold pairs alternate order.
These are warm-process measurements; this driver makes no performance claim.
"""

from std.benchmark import keep
from std.collections import List
from std.memory import bitcast
from std.sys import argv, size_of
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

import mojj as jj
from mojj.nouns import NounDType


struct Case:
    comptime POSINF = "equal bind _"
    comptime NEGINF = "equal bind __"
    comptime NOT = "equal bind 0"
    comptime NAN = "unequal reflex"
    comptime INF = "numpy.isposinf or numpy.isneginf"
    comptime FOLD = "numpy.sum of (numpy.isposinf or numpy.isneginf)"
    comptime SIGNBIT = "(less bind 0.0) of (1.0 bind numpy.copysign)"
    comptime SIGNBIT_FOLD = "numpy.sum of ((less bind 0.0) of (1.0 bind numpy.copysign))"



def label[recipe: StringLiteral]() -> String:
    comptime if recipe == Case.POSINF:
        return "isposinf"
    elif recipe == Case.NEGINF:
        return "isneginf"
    elif recipe == Case.NOT:
        return "logical_not"
    elif recipe == Case.NAN:
        return "isnan"
    elif recipe == Case.INF:
        return "isinf"
    elif recipe == Case.SIGNBIT:
        return "signbit"
    elif recipe == Case.SIGNBIT_FOLD:
        return "sum_signbit"
    else:
        return "sum_isinf"


comptime WRITTEN = 0
comptime OPTIMIZED = 1
comptime NATIVE = 2
comptime BLOCKS = 6
comptime TARGET_NS = 2_000_000
comptime MAX_REPS = 16 * 65_536


@always_inline
def native[recipe: StringLiteral](source: jj.Noun) raises -> jj.Noun:
    comptime if recipe == Case.POSINF:
        return jj.numpy_isposinf(source)
    elif recipe == Case.NEGINF:
        return jj.numpy_isneginf(source)
    elif recipe == Case.NOT:
        return jj.numpy_logical_not(source)
    elif recipe == Case.NAN:
        return jj.numpy_isnan(source)
    elif recipe == Case.INF:
        return jj.numpy_isinf(source)
    elif recipe == Case.SIGNBIT:
        return jj.numpy_signbit(source)
    elif recipe == Case.SIGNBIT_FOLD:
        # Materializing native control for the optimized fused sum.
        return jj.numpy_sum(jj.numpy_signbit(source))
    else:
        # The direct infinity count is an untimed control.
        return jj.numpy_sum(jj.numpy_isinf(source))


@no_inline
def invoke[recipe: StringLiteral, path: Int](source: jj.Noun) raises -> jj.Noun:
    comptime if path == NATIVE:
        return native[recipe](source)
    else:
        return jj.Expr[recipe, optimize=path == OPTIMIZED].monad(source)


def atom_bits(source: jj.Noun, i: Int) -> UInt64:
    if source.is_int():
        var value = source.int_value if source.is_scalar() else source.int_values[i]
        return bitcast[DType.uint64](Int64(value))
    if source.is_float64():
        var value = source.float_value if source.is_scalar() else source.float_values[i]
        return bitcast[DType.uint64](value)
    return UInt64(Int(source.bool_value if source.is_scalar() else source.bool_values[i]))


def same_storage(actual: jj.Noun, expected: jj.Noun) raises:
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.rank, expected.rank)
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.length(), expected.length())
    assert_equal(len(actual.int_values), len(expected.int_values))
    assert_equal(len(actual.float_values), len(expected.float_values))
    assert_equal(len(actual.bool_values), len(expected.bool_values))
    for i in range(expected.length()):
        assert_equal(atom_bits(actual, i), atom_bits(expected, i))


def preflight[recipe: StringLiteral](source: jj.Noun) raises -> UInt64:
    comptime if recipe == Case.SIGNBIT or recipe == Case.SIGNBIT_FOLD:
        assert_true(source.is_float64())
    var expected = native[recipe](source)
    comptime if recipe == Case.FOLD or recipe == Case.SIGNBIT_FOLD:
        assert_true(expected.is_int() and expected.is_scalar())
    else:
        assert_true(expected.is_bool())
        assert_equal(expected.rank, source.rank)
        assert_equal(expected.dims(), source.dims())
    same_storage(invoke[recipe, WRITTEN](source), expected)
    var optimized = invoke[recipe, OPTIMIZED](source)
    same_storage(optimized, expected)
    return atom_bits(optimized, 0) if optimized.length() else UInt64(0)


def mutation_values(dtype: NounDType) -> jj.Noun:
    if dtype == NounDType.INT:
        return jj.Noun(List[Int]([
            0, 1, -1, Int.MIN, Int.MAX, 2, -2, 3,
            -3, 4_294_967_295, -4_294_967_295, 4_294_967_296,
            -4_294_967_296, 9_007_199_254_740_991,
            9_007_199_254_740_992, 9_007_199_254_740_993,
        ]))
    if dtype == NounDType.BOOL:
        return jj.Noun(List[Bool]([False, True]))
    var bits: List[UInt64] = [
        0x0000000000000000, 0x8000000000000000,
        0x0000000000000001, 0x8000000000000001,
        0x000fffffffffffff, 0x800fffffffffffff,
        0x0010000000000000, 0x8010000000000000,
        0x7fefffffffffffff, 0xffefffffffffffff,
        0x7ff0000000000000, 0xfff0000000000000,
        0x7ff8000000000011, 0xfff8000000000042,
        0x7ff0000000000017, 0xfff0000000000043,
    ]
    var values = List[Float64](capacity=len(bits))
    for state in bits:
        values.append(bitcast[DType.float64](state))
    return jj.Noun.from_owned_float64(values^)


def make_source(states: jj.Noun, dims: List[Int]) raises -> jj.Noun:
    var n = 1
    for extent in dims:
        n *= extent
    if states.is_int():
        var values = List[Int](capacity=n)
        for i in range(n):
            values.append(states.int_values[i % states.length()])
        return jj.Noun(values).with_shape(dims)
    if states.is_bool():
        var values = List[Bool](capacity=n)
        for i in range(n):
            values.append(states.bool_values[i % states.length()])
        return jj.Noun(values).with_shape(dims)
    var values = List[Float64](capacity=n)
    for i in range(n):
        values.append(states.float_values[i % states.length()])
    return jj.Noun.from_owned_float64(values^).with_shape(dims)


def vary(mut source: jj.Noun, states: jj.Noun, i: Int):
    var j = i % states.length()
    if source.is_int():
        if source.is_scalar():
            source.int_value = states.int_values[j]
        else:
            source.int_values[0] = states.int_values[j]
    elif source.is_float64():
        if source.is_scalar():
            source.float_value = states.float_values[j]
        else:
            source.float_values[0] = states.float_values[j]
    else:
        if source.is_scalar():
            source.bool_value = states.bool_values[j]
        else:
            source.bool_values[0] = states.bool_values[j]


def consume(source: jj.Noun):
    if not source.is_scalar():
        if source.is_int():
            keep(source.int_values.unsafe_ptr())
        elif source.is_float64():
            keep(source.float_values.unsafe_ptr())
        else:
            keep(source.bool_values.unsafe_ptr())
        keep(source._dimensions.unsafe_ptr())
    keep(atom_bits(source, 0))


def measure[recipe: StringLiteral, path: Int](mut source: jj.Noun, states: jj.Noun, reps: Int) raises -> Int:
    var start = perf_counter_ns()
    for i in range(reps):
        vary(source, states, i)
        consume(source)
        var result = invoke[recipe, path](source)
        consume(result)
    return Int(perf_counter_ns() - start)


def calibrate[recipe: StringLiteral, path: Int](mut source: jj.Noun, states: jj.Noun) raises -> Int:
    var reps = states.length()
    while True:
        var elapsed = measure[recipe, path](source, states, reps)
        if elapsed >= TARGET_NS * 2 or reps == MAX_REPS:
            return reps
        reps = min(MAX_REPS, reps * 2)


def sample[recipe: StringLiteral, path: Int](
    mut source: jj.Noun, states: jj.Noun, shape: String,
    block: Int, order: Int, mut reps: Int,
) raises:
    var elapsed = measure[recipe, path](source, states, reps)
    while elapsed < TARGET_NS and reps < MAX_REPS:
        reps = min(MAX_REPS, reps * 2)
        elapsed = measure[recipe, path](source, states, reps)
    comptime method = "written" if path == WRITTEN else ("optimized" if path == OPTIMIZED else "native")
    print(label[recipe](), source.dtype.describe(), shape, source.rank,
          source.length(), states.length(), block, order, method, reps,
          elapsed, Float64(elapsed) / Float64(reps), elapsed >= TARGET_NS, sep=",")


def run[recipe: StringLiteral](mut source: jj.Noun, states: jj.Noun, timed: Bool) raises:
    var first = preflight[recipe](source)
    var changed = False
    for i in range(states.length()):
        vary(source, states, i)
        assert_equal(atom_bits(source, 0), atom_bits(states, i))
        var witness = preflight[recipe](source)
        changed = changed or witness != first
    # Integer/Bool infinity and NaN classifications are constant by domain.
    if source.is_float64() or recipe == Case.NOT:
        assert_true(changed)
    if not timed:
        return
    var dims = source.dims()
    var shape = String("scalar")
    if len(dims):
        shape = String(dims[0])
        for axis in range(1, len(dims)):
            shape += "x" + String(dims[axis])
    var written_reps = calibrate[recipe, WRITTEN](source, states)
    var optimized_reps = calibrate[recipe, OPTIMIZED](source, states)
    var native_reps = 0
    comptime if recipe != Case.FOLD:
        native_reps = calibrate[recipe, NATIVE](source, states)
    for block in range(BLOCKS):
        comptime if recipe == Case.FOLD:
            # Three pairs in each order; this is a separate two-way control.
            for order in range(2):
                if (block + order) % 2 == WRITTEN:
                    sample[recipe, WRITTEN](source, states, shape, block, order + 1, written_reps)
                else:
                    sample[recipe, OPTIMIZED](source, states, shape, block, order + 1, optimized_reps)
        else:
            # Three rotations and their reverses cover every permutation.
            var start = block % 3
            var step = 1 if block < 3 else 2
            for order in range(3):
                var path = (start + order * step) % 3
                if path == WRITTEN:
                    sample[recipe, WRITTEN](source, states, shape, block, order + 1, written_reps)
                elif path == OPTIMIZED:
                    sample[recipe, OPTIMIZED](source, states, shape, block, order + 1, optimized_reps)
                else:
                    sample[recipe, NATIVE](source, states, shape, block, order + 1, native_reps)


def suite[recipe: StringLiteral](timed: Bool) raises:
    assert_equal(jj.Expr[recipe].describe(),
                 jj.Expr[recipe, optimize=False].describe())
    for dtype in [NounDType.INT, NounDType.BOOL, NounDType.FLOAT64]:
        comptime if recipe == Case.SIGNBIT or recipe == Case.SIGNBIT_FOLD:
            if dtype != NounDType.FLOAT64:
                continue
        var states = mutation_values(dtype)
        for dims in [List[Int]([0]), List[Int]([0, 3]), List[Int]([2, 0])]:
            _ = preflight[recipe](make_source(states, dims))
        for dims in [List[Int](), List[Int]([16]), List[Int]([16_384]), List[Int]([32, 32])]:
            var source = make_source(states, dims)
            run[recipe](source, states, timed)


def main() raises:
    comptime assert size_of[Int]() == size_of[Int64]()
    var args = argv()
    var fold = False
    var signbit = False
    var timed = True
    for i in range(1, len(args)):
        if args[i] == "--fold":
            fold = True
        elif args[i] == "--signbit":
            signbit = True
        elif args[i] == "--check":
            timed = False
        else:
            raise Error("usage: classifier_bodies [--signbit] [--fold] [--check]")
    print("case,dtype,shape,rank,atoms,mutation_states,block,order,method,reps,elapsed_ns,ns_per_call,target_met")
    if signbit:
        if fold:
            suite[Case.SIGNBIT_FOLD](timed)
        else:
            suite[Case.SIGNBIT](timed)
    elif fold:
        suite[Case.FOLD](timed)
    else:
        suite[Case.POSINF](timed)
        suite[Case.NEGINF](timed)
        suite[Case.NOT](timed)
        suite[Case.NAN](timed)
        suite[Case.INF](timed)
