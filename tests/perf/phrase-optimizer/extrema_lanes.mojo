"""Pair negated-minimum phrases with their maximum recipes in one binary.

Run from the repository root:
    pixi run mojo run --fp-mode contract=off -I src tests/perf/phrase-optimizer/extrema_lanes.mojo

Both optimize=False and optimize=True execute runtime inputs. Preflight compares
dtype, shape and every Float64 bit against the unoptimized phrase and the named
maximum word. It covers every mutation used for timing, including NaN payloads,
signs and signaling bits. Scalar mixed-NaN cases are omitted as duplicates of
all-NaN scalars. Array cases include vectors and matrix row/column reductions.

CSV timings include mutation, invocation, result consumption and destruction.
Input construction, bit checks and printing are untimed. Each mode uses
complete 17-state cycles. Paired order alternates. Each mode calibrates its
own repetition count to 4 ms, subject to a fixed cap, for a 2 ms sample target.
These are warm-process data. The benchmark makes no performance claim.
"""

from std.benchmark import keep
from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

from mojj import Expr, Noun


comptime FINITE = 0
comptime MIXED_NAN = 1
comptime ALL_NAN = 2
comptime MUTATIONS = 17
comptime BLOCKS = 6
comptime TARGET_NS = 2_000_000
comptime MAX_REPS = MUTATIONS * 4096

comptime MAX_PHRASE = "numpy.negative of numpy.min of numpy.negative"
comptime NANMAX_PHRASE = "numpy.negative of numpy.nanmin of numpy.negative"
comptime MAX_ROWS = "numpy.negative of (numpy.min axis _1) of numpy.negative"
comptime NANMAX_ROWS = "numpy.negative of (numpy.nanmin axis _1) of numpy.negative"
comptime MAX_COLS = "numpy.negative of (numpy.min axis 0) of numpy.negative"
comptime NANMAX_COLS = "numpy.negative of (numpy.nanmin axis 0) of numpy.negative"


@no_inline
def invoke[phrase: StringLiteral, optimize: Bool](source: Noun) raises -> Noun:
    return Expr[phrase, optimize=optimize].monad(source)


def nan_value(i: Int) -> Float64:
    var variant = i % MUTATIONS
    var bits = UInt64(0x7ff0000000000100) + UInt64(variant + 1)
    if variant % 2:
        bits |= UInt64(0x8000000000000000)
    if variant % 3 == 0:
        bits |= UInt64(0x0008000000000000)
    return bitcast[DType.float64](bits)


def make_source[profile: Int](n: Int, *, scalar: Bool = False) -> Noun:
    if scalar:
        return Noun(-0. if profile == FINITE else nan_value(0))
    var values = List[Float64](capacity=n)
    for i in range(n):
        comptime if profile == ALL_NAN:
            values.append(nan_value(i))
        elif profile == MIXED_NAN:
            values.append(nan_value(i) if i % 7 == 0 else Float64(i % 53 - 52) / 11.0)
        else:
            values.append(Float64(i % 53 - 52) / 11.0)
    comptime if profile == FINITE:
        # The initial, untimed preflight includes a signed-zero tie.
        values[0] = -0.
        values[n - 1] = 0.
    return Noun.from_owned_float64(values^)


def matrix[profile: Int](side: Int) raises -> Noun:
    return make_source[profile](side * side).with_shape([side, side])


def vary[profile: Int](mut source: Noun, i: Int):
    var variant = i % MUTATIONS
    var finite = Float64(variant + 1) / 7.0
    if source.is_scalar():
        source.float_value = finite if profile == FINITE else nan_value(variant)
        return
    comptime if profile == FINITE:
        source.float_values[0] = finite
        source.float_values[source.length() - 1] = finite + 1.
    elif profile == MIXED_NAN:
        # Max's first NaN and nanmax's final finite candidate both vary.
        source.float_values[0] = nan_value(variant)
        source.float_values[source.length() - 1] = finite
    else:
        source.float_values[0] = nan_value(variant)


def same_bits(actual: Noun, expected: Noun) raises:
    assert_true(actual.dtype == expected.dtype)
    assert_true(actual.is_float64())
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.length(), expected.length())
    for i in range(actual.length()):
        assert_equal(bitcast[DType.uint64](actual.at(i).as_float()),
                     bitcast[DType.uint64](expected.at(i).as_float()))


def preflight[phrase: StringLiteral, native: StringLiteral](source: Noun) raises:
    var reference = invoke[phrase, False](source)
    same_bits(invoke[phrase, True](source), reference)
    same_bits(Expr[native].monad(source), reference)


def consume(source: Noun):
    if source.is_scalar():
        keep(bitcast[DType.uint64](source.float_value))
    else:
        keep(source.float_values.unsafe_ptr())
        keep(bitcast[DType.uint64](source.float_values[0]))
        keep(bitcast[DType.uint64](source.float_values[source.length() - 1]))


def measure[phrase: StringLiteral, optimize: Bool, profile: Int](
    mut source: Noun, reps: Int,
) raises -> Int:
    var start = perf_counter_ns()
    for i in range(reps):
        vary[profile](source, i)
        consume(source)
        var result = invoke[phrase, optimize](source)
        consume(result)
    return Int(perf_counter_ns() - start)


def calibrate[phrase: StringLiteral, optimize: Bool, profile: Int](
    mut source: Noun,
) raises -> Int:
    var reps = MUTATIONS
    while True:
        var elapsed = measure[phrase, optimize, profile](source, reps)
        if elapsed >= TARGET_NS * 2 or reps == MAX_REPS:
            return reps
        reps = min(MAX_REPS, reps * 2)


def run[phrase: StringLiteral, native: StringLiteral, profile: Int](
    name: String, var source: Noun,
) raises:
    var dims = source.dims()
    var shape = String("scalar")
    if source.rank:
        shape = String(dims[0])
        for axis in range(1, len(dims)):
            shape += "x" + String(dims[axis])
    preflight[phrase, native](source)
    for i in range(MUTATIONS):
        vary[profile](source, i)
        preflight[phrase, native](source)
    var written_reps = calibrate[phrase, False, profile](source)
    var compiled_reps = calibrate[phrase, True, profile](source)
    comptime data = "finite" if profile == FINITE else ("mixed_nan" if profile == MIXED_NAN else "all_nan")
    for block in range(BLOCKS):
        var written: Int
        var compiled: Int
        if block % 2 == 0:
            written = measure[phrase, False, profile](source, written_reps)
            compiled = measure[phrase, True, profile](source, compiled_reps)
        else:
            compiled = measure[phrase, True, profile](source, compiled_reps)
            written = measure[phrase, False, profile](source, written_reps)
        print(name, data, shape, source.rank, source.length(), block,
              "reference" if block % 2 == 0 else "optimized",
              written_reps, compiled_reps, written, compiled,
              Float64(written) / Float64(written_reps),
              Float64(compiled) / Float64(compiled_reps),
              written >= TARGET_NS and compiled >= TARGET_NS, sep=",")


def suite[profile: Int]() raises:
    comptime if profile != MIXED_NAN:
        run[MAX_PHRASE, "numpy.max", profile]("max_scalar", make_source[profile](1, scalar=True))
        run[NANMAX_PHRASE, "numpy.nanmax", profile]("nanmax_scalar", make_source[profile](1, scalar=True))
    for n in [16, 1024, 65536]:
        run[MAX_PHRASE, "numpy.max", profile]("max_vector", make_source[profile](n))
        run[NANMAX_PHRASE, "numpy.nanmax", profile]("nanmax_vector", make_source[profile](n))
    for side in [4, 32, 128]:
        run[MAX_ROWS, "numpy.max axis _1", profile]("max_rows", matrix[profile](side))
        run[NANMAX_ROWS, "numpy.nanmax axis _1", profile]("nanmax_rows", matrix[profile](side))
        run[MAX_COLS, "numpy.max axis 0", profile]("max_columns", matrix[profile](side))
        run[NANMAX_COLS, "numpy.nanmax axis 0", profile]("nanmax_columns", matrix[profile](side))


def main() raises:
    print("case,data,shape,rank,length,block,first,written_reps,compiled_reps,written_total_ns,compiled_total_ns,written_ns,compiled_ns,target_met")
    suite[FINITE]()
    suite[MIXED_NAN]()
    suite[ALL_NAN]()
