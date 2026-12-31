"""Compare the explicit Float64 and Int64 magnitude bodies with native abs.

From the Mojj repository root (Mojo 1.1.0):
    pixi run mojo build --fp-mode contract=off -I src \
        tests/perf/phrase-optimizer/magnitude_bodies.mojo -o ./magnitude_bodies
    ./magnitude_bodies --check
    ./magnitude_bodies

Preflight checks every active atom bit, dtype, shape, complete result storage,
and input preservation. Empty shapes and special-value scalars are untimed.
Timed cases are scalars, vector32, matrix1024, and vector65536 for both dtypes.
Each path calibrates independently to 4 ms for a 2 ms sample target. Six blocks
cover all method orders. Samples repeat complete 17-state mutation cycles and
check their weighted observation totals. Timings include mutation, invocation,
three output observations, and result destruction; setup and checks are untimed.
"""

from std.benchmark import keep
from std.collections import List
from std.memory import bitcast
from std.sys import argv, size_of
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

import mojj as jj
from mojj._recipes import _ABSOLUTE, _RECIPES
from mojj.nouns import NounDType
from mojj.strings import _Verb


comptime FLOAT_MAGNITUDE = "numpy.copysign bind 1.0"
comptime INT_MAGNITUDE = "right numpy.multiply ((gather bind 1 _1) of (less bind 0))"
comptime MUTATIONS = 17
comptime BLOCKS = 6
comptime TARGET_NS = 2_000_000
comptime MAX_REPS = MUTATIONS * 65_536
comptime MAGNITUDE_MASK = UInt64(0x7fffffffffffffff)


struct Path:
    comptime WRITTEN = 0
    comptime OPTIMIZED = 1
    comptime NATIVE = 2


@no_inline
def invoke[path: Int](source: jj.Noun) raises -> jj.Noun:
    comptime if path == Path.NATIVE:
        return jj.numpy_absolute(source)
    else:
        if source.is_int():
            return jj.Expr[INT_MAGNITUDE, optimize=path == Path.OPTIMIZED].monad(source)
        return jj.Expr[FLOAT_MAGNITUDE, optimize=path == Path.OPTIMIZED].monad(source)


def atom_bits(source: jj.Noun, i: Int) -> UInt64:
    if source.is_int():
        return bitcast[DType.uint64](Int64(source.int_value if source.is_scalar() else source.int_values[i]))
    return bitcast[DType.uint64](source.float_value if source.is_scalar() else source.float_values[i])


def same_storage(actual: jj.Noun, expected: jj.Noun) raises:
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


def check(actual: jj.Noun, source: jj.Noun) raises:
    assert_true(source.is_int() or source.is_float64())
    assert_true(actual.dtype == source.dtype)
    assert_equal(actual.rank, source.rank)
    assert_equal(actual.dims(), source.dims())
    assert_equal(actual.length(), source.length())
    for i in range(source.length()):
        var bits = atom_bits(source, i)
        # Unsigned subtraction gives modulo-2**64 abs, including Int.MIN.
        # Clearing only the float sign preserves quiet/signaling NaN payloads.
        var expected = bits & MAGNITUDE_MASK
        if source.is_int():
            expected = UInt64(0) - bits if bits >> 63 != 0 else bits
        assert_equal(atom_bits(actual, i), expected)


def observation(source: jj.Noun) -> UInt64:
    if source.length() == 0:
        return UInt64(0)
    return (atom_bits(source, 0)
            + UInt64(2) * atom_bits(source, source.length() // 2)
            + UInt64(4) * atom_bits(source, source.length() - 1))


def preflight(source: jj.Noun) raises -> UInt64:
    var before = source.copy()
    var native = invoke[Path.NATIVE](source)
    check(native, before)
    same_storage(source, before)
    var written = invoke[Path.WRITTEN](source)
    check(written, before)
    same_storage(written, native)
    same_storage(source, before)
    var optimized = invoke[Path.OPTIMIZED](source)
    check(optimized, before)
    same_storage(optimized, native)
    same_storage(source, before)
    var witness = observation(native)
    assert_equal(observation(written), witness)
    assert_equal(observation(optimized), witness)
    return witness


def vary(mut source: jj.Noun, i: Int):
    # Adjacent calls and cycle wrap have different magnitudes. Only the first
    # atom changes, leaving special values elsewhere in timed arrays intact.
    var value = i % MUTATIONS + 1
    if i % 2:
        value = -value
    if source.is_int():
        if source.is_scalar():
            source.int_value = value
        else:
            source.int_values[0] = value
    else:
        var float_value = Float64(value) / 7.0
        if source.is_scalar():
            source.float_value = float_value
        else:
            source.float_values[0] = float_value


def consume(source: jj.Noun):
    if not source.is_scalar():
        if source.is_int():
            keep(source.int_values.unsafe_ptr())
        else:
            keep(source.float_values.unsafe_ptr())
        keep(source._dimensions.unsafe_ptr())
    keep(atom_bits(source, 0))


def measure[path: Int](mut source: jj.Noun, cycle_checksum: UInt64, reps: Int, mut checksum: UInt64) raises -> Int:
    assert_true(reps >= MUTATIONS and reps % MUTATIONS == 0)
    checksum = UInt64(0)
    var start = perf_counter_ns()
    for i in range(reps):
        var state = i % MUTATIONS
        vary(source, state)
        consume(source)
        var result = invoke[path](source)
        consume(result)
        checksum += UInt64(state + 1) * observation(result)
    var elapsed = Int(perf_counter_ns() - start)
    keep(checksum)
    assert_equal(checksum, cycle_checksum * UInt64(reps // MUTATIONS))
    return elapsed


def calibrate[path: Int](mut source: jj.Noun, cycle_checksum: UInt64) raises -> Int:
    var reps = MUTATIONS
    var checksum = UInt64(0)
    while True:
        var elapsed = measure[path](source, cycle_checksum, reps, checksum)
        if elapsed >= TARGET_NS * 2 or reps == MAX_REPS:
            return reps
        reps = min(MAX_REPS, reps * 2)


def sample[path: Int](mut source: jj.Noun, shape: String, cycle_checksum: UInt64, block: Int, order: Int, mut reps: Int) raises:
    var checksum = UInt64(0)
    var elapsed = measure[path](source, cycle_checksum, reps, checksum)
    while elapsed < TARGET_NS and reps < MAX_REPS:
        reps = min(MAX_REPS, reps * 2)
        elapsed = measure[path](source, cycle_checksum, reps, checksum)
    comptime method = "written" if path == Path.WRITTEN else ("optimized" if path == Path.OPTIMIZED else "native")
    print(source.dtype.describe(), shape, source.rank, source.length(), MUTATIONS,
          block, order, method, reps, elapsed, Float64(elapsed) / Float64(reps),
          elapsed >= TARGET_NS, cycle_checksum, checksum, sep=",")


def run(mut source: jj.Noun, timed: Bool) raises:
    _ = preflight(source)
    var cycle_checksum = UInt64(0)
    var previous = UInt64(0)
    var first = UInt64(0)
    for state in range(MUTATIONS):
        vary(source, state)
        var current = preflight(source)
        if state == 0:
            first = current
        else:
            assert_true(current != previous)
        previous = current
        cycle_checksum += UInt64(state + 1) * current
    assert_true(previous != first)
    if not timed:
        return
    var shape = String("scalar")
    if not source.is_scalar():
        var dims = source.dims()
        shape = String(dims[0])
        for axis in range(1, len(dims)):
            shape += "x" + String(dims[axis])
    var written_reps = calibrate[Path.WRITTEN](source, cycle_checksum)
    var optimized_reps = calibrate[Path.OPTIMIZED](source, cycle_checksum)
    var native_reps = calibrate[Path.NATIVE](source, cycle_checksum)
    for block in range(BLOCKS):
        var first_path = block % 3
        var step = 1 if block < 3 else 2
        for order in range(3):
            var path = (first_path + order * step) % 3
            if path == Path.WRITTEN:
                sample[Path.WRITTEN](source, shape, cycle_checksum, block, order + 1, written_reps)
            elif path == Path.OPTIMIZED:
                sample[Path.OPTIMIZED](source, shape, cycle_checksum, block, order + 1, optimized_reps)
            else:
                sample[Path.NATIVE](source, shape, cycle_checksum, block, order + 1, native_reps)


def make_source(dtype: NounDType, dims: List[Int]) raises -> jj.Noun:
    if len(dims) == 0:
        return jj.Noun(-7) if dtype == NounDType.INT else jj.Noun(-7.0)
    var n = 1
    for extent in dims:
        n *= extent
    if dtype == NounDType.INT:
        var values = List[Int](capacity=n)
        for i in range(n):
            values.append(i % 53 - 26)
        var special: List[Int] = [
            Int.MIN, Int.MIN + 1, Int.MAX, -1, 0, 1,
            9_007_199_254_740_993, -9_007_199_254_740_993,
        ]
        for i in range(min(max(0, n - 1), len(special))):
            values[i + 1] = special[i]
        return jj.Noun(values).with_shape(dims)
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


def check_recipe[phrase: StringLiteral]():
    comptime root = jj.Expr[phrase].ast.root
    comptime recipe = _Verb[phrase, root].recipe
    comptime assert recipe >= 0
    comptime assert _RECIPES[recipe].word == "numpy.absolute"
    comptime assert _RECIPES[recipe].phrase == phrase
    comptime assert _Verb[phrase, root, False, False].recipe == -1


def main() raises:
    comptime assert size_of[Int]() == size_of[Int64]()
    comptime assert _ABSOLUTE.phrase == FLOAT_MAGNITUDE
    comptime assert _ABSOLUTE.integral_phrase.value() == INT_MAGNITUDE
    check_recipe[FLOAT_MAGNITUDE]()
    check_recipe[INT_MAGNITUDE]()
    assert_equal(jj.Expr[FLOAT_MAGNITUDE].describe(), jj.Expr[FLOAT_MAGNITUDE, optimize=False].describe())
    assert_equal(jj.Expr[INT_MAGNITUDE].describe(), jj.Expr[INT_MAGNITUDE, optimize=False].describe())
    var timed = True
    var args = argv()
    for i in range(1, len(args)):
        if args[i] == "--check":
            timed = False
        else:
            raise Error("usage: magnitude_bodies [--check]")
    for dtype in [NounDType.INT, NounDType.FLOAT64]:
        var scalars = make_source(dtype, [32])
        for i in range(scalars.length()):
            _ = preflight(scalars.at(i))
        _ = preflight(make_source(dtype, [0]))
        _ = preflight(make_source(dtype, [2, 0, 3]))
    if timed:
        print("dtype,shape,rank,atoms,mutation_states,block,order,method,reps,elapsed_ns,ns_per_call,target_met,cycle_checksum,batch_checksum")
    for dtype in [NounDType.INT, NounDType.FLOAT64]:
        for dims in [List[Int](), List[Int]([32]), List[Int]([32, 32]), List[Int]([65_536])]:
            var source = make_source(dtype, dims)
            run(source, timed)
    if not timed:
        print("magnitude preflight passed")
