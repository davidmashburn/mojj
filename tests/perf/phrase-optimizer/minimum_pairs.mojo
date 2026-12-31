"""Bounded Float64 timings for the literal pair-minimum phrase.

Build and run instructions are in the adjacent README.

Each case compares Expr[PAIR], Expr[PAIR, optimize=False], and the direct
jj.numpy_minimum function. Quiet and right-signaling-NaN workloads are separate;
the latter place one signaling NaN at either end of the right input. Floating
point exception flags are deliberately outside this benchmark's checks.

Before timing, all 16 mutation states must match the direct function in dtype,
rank, dimensions, length, and every Float64 bit, without mutating either input.
Explicit scalar controls also check signed-zero ties and NaN payload choices.
Every timed batch covers whole mutation cycles and validates a weighted sum
of the first, middle, and last result bits against preflight. Empty results
use a zero witness, and all empty input/result accesses are guarded.

Timings include input mutation, no-inline invocation, result allocation,
observation and destruction. Input construction, printing and full bit checks
are untimed.
Each path calibrates independently to 2 ms, capped at 65,536 calls. Six measurement
blocks use all six path orders. CSV rows report per-call median/range, median
within-block ratios, and the six raw per-call samples separated by semicolons.
The target flag is false if any retained sample falls below 1 ms. The 16 cases
use at most 1,024 atoms per input.
"""

from std.benchmark import keep
from std.collections import List
from std.memory import bitcast
from std.sys import argv
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

import mojj as jj
from mojj.strings import _Verb


comptime PAIR = "(numpy.copysign numpy.copysign left) ((numpy.min of append) rank 0) ((numpy.copysign numpy.copysign left) reflex)"
comptime MUTATIONS = 16
comptime BLOCKS = 6
comptime TARGET_NS = 1_000_000
comptime MAX_REPS = MUTATIONS * 4096
comptime EXPECTED_CASES = 16


struct Path:
    comptime WRITTEN = 0
    comptime OPTIMIZED = 1
    comptime DIRECT = 2


struct Profile:
    comptime QUIET = 0
    comptime SNAN_RIGHT_FIRST = 1
    comptime SNAN_RIGHT_LAST = 2


@fieldwise_init
struct Summary(ImplicitlyCopyable):
    var low: Float64
    var median: Float64
    var high: Float64


@no_inline
def invoke[path: Int](x: jj.Noun, y: jj.Noun) raises -> jj.Noun:
    comptime if path == Path.DIRECT:
        return jj.numpy_minimum(x, y)
    else:
        return jj.Expr[PAIR, optimize=path == Path.OPTIMIZED].dyad(x, y)


def atom_bits(source: jj.Noun, i: Int) -> UInt64:
    return bitcast[DType.uint64](source.float_value if source.is_scalar() else source.float_values[i])


def same_bits(actual: jj.Noun, expected: jj.Noun) raises:
    assert_true(actual.is_float64() and expected.is_float64())
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.rank, expected.rank)
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.length(), expected.length())
    assert_equal(len(actual.float_values), len(expected.float_values))
    for i in range(expected.length()):
        assert_equal(atom_bits(actual, i), atom_bits(expected, i))


def observation(source: jj.Noun) -> UInt64:
    if source.length() == 0:
        return UInt64(0)
    # UInt64 arithmetic intentionally wraps, as in equal_bodies.mojo.
    return (atom_bits(source, 0)
            + UInt64(2) * atom_bits(source, source.length() // 2)
            + UInt64(4) * atom_bits(source, source.length() - 1))


def preflight(x: jj.Noun, y: jj.Noun) raises -> UInt64:
    var before_x = x.copy()
    var before_y = y.copy()
    var expected = invoke[Path.DIRECT](x, y)
    var written = invoke[Path.WRITTEN](x, y)
    var optimized = invoke[Path.OPTIMIZED](x, y)
    same_bits(written, expected)
    same_bits(optimized, expected)
    same_bits(x, before_x)
    same_bits(y, before_y)
    var witness = observation(expected)
    assert_equal(observation(written), witness)
    assert_equal(observation(optimized), witness)
    return witness


def quiet_states[right: Bool]() -> jj.Noun:
    var bits: List[UInt64] = [
        0x0000000000000000, 0x8000000000000000,
        0x0000000000000000, 0x8000000000000000,
        0xbff0000000000000, 0x3ff0000000000000,
        0xfff0000000000000, 0x7ff0000000000000,
        0x0000000000000001, 0x8000000000000001,
        0x7ff8000000000011, 0xfff8000000000042,
        0x3ff0000000000000, 0x7ff8000000000011,
        0xfff8000000000042, 0x7fefffffffffffff,
    ]
    comptime if right:
        bits = [
            0x8000000000000000, 0x0000000000000000,
            0x0000000000000000, 0x8000000000000000,
            0x3ff0000000000000, 0xbff0000000000000,
            0x7ff0000000000000, 0xfff0000000000000,
            0x0000000000000000, 0x8000000000000000,
            0x3ff0000000000000, 0xbff0000000000000,
            0xfff8000000000042, 0xfff8000000000042,
            0x7ff8000000000011, 0x7fefffffffffffff,
        ]
    var values = List[Float64](capacity=MUTATIONS)
    for raw in bits:
        values.append(bitcast[DType.float64](raw))
    return jj.Noun.from_owned_float64(values^)


def signaling_states() -> jj.Noun:
    var values = List[Float64](capacity=MUTATIONS)
    for state in range(MUTATIONS):
        var raw = UInt64(0x7ff0000000000100) + UInt64(state + 1)
        if state % 2:
            raw |= UInt64(0x8000000000000000)
        values.append(bitcast[DType.float64](raw))
    return jj.Noun.from_owned_float64(values^)


def make_source(states: jj.Noun, dims: List[Int]) raises -> jj.Noun:
    var n = 1
    for extent in dims:
        n *= extent
    var values = List[Float64](capacity=n)
    for i in range(n):
        values.append(states.float_values[i % MUTATIONS])
    return jj.Noun.from_owned_float64(values^).with_shape(dims)


def anchor[profile: Int](source: jj.Noun) -> Int:
    return source.length() - 1 if profile == Profile.SNAN_RIGHT_LAST else 0


def vary[profile: Int](mut source: jj.Noun, states: jj.Noun, state: Int):
    if source.length() == 0:
        return
    if source.is_scalar():
        source.float_value = states.float_values[state]
    else:
        source.float_values[anchor[profile](source)] = states.float_values[state]


def consume(source: jj.Noun):
    if not source.is_scalar():
        keep(source.float_values.unsafe_ptr())
        keep(source._dimensions.unsafe_ptr())
    if source.length():
        keep(atom_bits(source, 0))


def measure[path: Int, profile: Int](
    mut x: jj.Noun, mut y: jj.Noun, left_states: jj.Noun,
    right_states: jj.Noun, cycle_checksum: UInt64, reps: Int,
) raises -> Int:
    assert_true(reps >= MUTATIONS and reps % MUTATIONS == 0)
    var checksum = UInt64(0)
    var start = perf_counter_ns()
    for i in range(reps):
        var state = i % MUTATIONS
        vary[profile](x, left_states, state)
        vary[profile](y, right_states, state)
        consume(x)
        consume(y)
        var result = invoke[path](x, y)
        consume(result)
        checksum += UInt64(state + 1) * observation(result)
    var elapsed = Int(perf_counter_ns() - start)
    keep(checksum)
    assert_equal(checksum, cycle_checksum * UInt64(reps // MUTATIONS))
    return elapsed


def calibrate[path: Int, profile: Int](
    mut x: jj.Noun, mut y: jj.Noun, left_states: jj.Noun,
    right_states: jj.Noun, cycle_checksum: UInt64,
) raises -> Int:
    var reps = MUTATIONS
    while True:
        var elapsed = measure[path, profile](x, y, left_states, right_states, cycle_checksum, reps)
        if elapsed >= TARGET_NS * 2 or reps == MAX_REPS:
            return reps
        reps = min(MAX_REPS, reps * 2)


def summarize(samples: List[Float64]) raises -> Summary:
    assert_equal(len(samples), BLOCKS)
    var values = samples.copy()
    for i in range(1, len(values)):
        var j = i
        while j > 0 and values[j] < values[j - 1]:
            var temp = values[j - 1]
            values[j - 1] = values[j]
            values[j] = temp
            j -= 1
    return Summary(values[0], (values[2] + values[3]) / 2., values[BLOCKS - 1])


def samples_text(samples: List[Float64]) -> String:
    var text = String(samples[0])
    for i in range(1, len(samples)):
        text += ";" + String(samples[i])
    return text^


def shape_name(source: jj.Noun) -> String:
    if source.is_scalar():
        return "scalar"
    var dims = source.dims()
    var name = String(dims[0])
    for i in range(1, len(dims)):
        name += "x" + String(dims[i])
    return name^


def run[profile: Int](
    name: String, mut x: jj.Noun, mut y: jj.Noun, output_dims: List[Int],
    left_states: jj.Noun, right_states: jj.Noun, timed: Bool,
) raises:
    assert_equal(left_states.length(), MUTATIONS)
    assert_equal(right_states.length(), MUTATIONS)
    var output = jj.numpy_minimum(x, y)
    assert_equal(output.dims(), output_dims)
    var cycle_checksum = UInt64(0)
    var first = UInt64(0)
    var changed = False
    for state in range(MUTATIONS):
        vary[profile](x, left_states, state)
        vary[profile](y, right_states, state)
        if x.length():
            assert_equal(atom_bits(x, anchor[profile](x)), atom_bits(left_states, state))
        if y.length():
            assert_equal(atom_bits(y, anchor[profile](y)), atom_bits(right_states, state))
        var witness = preflight(x, y)
        if state == 0:
            first = witness
        else:
            changed = changed or witness != first
        cycle_checksum += UInt64(state + 1) * witness
    assert_true(changed or output.length() == 0)
    if not timed:
        return
    var written_reps = calibrate[Path.WRITTEN, profile](x, y, left_states, right_states, cycle_checksum)
    var optimized_reps = calibrate[Path.OPTIMIZED, profile](x, y, left_states, right_states, cycle_checksum)
    var direct_reps = calibrate[Path.DIRECT, profile](x, y, left_states, right_states, cycle_checksum)
    var written_samples = List[Float64](capacity=BLOCKS)
    var optimized_samples = List[Float64](capacity=BLOCKS)
    var direct_samples = List[Float64](capacity=BLOCKS)
    var written_ratios = List[Float64](capacity=BLOCKS)
    var direct_ratios = List[Float64](capacity=BLOCKS)
    var all_targets_met = True
    for block in range(BLOCKS):
        var written_ns = 0
        var optimized_ns = 0
        var direct_ns = 0
        var first_path = block % 3
        var step = 1 if block < 3 else 2
        for order in range(3):
            var path = (first_path + order * step) % 3
            if path == Path.WRITTEN:
                written_ns = measure[Path.WRITTEN, profile](x, y, left_states, right_states, cycle_checksum, written_reps)
            elif path == Path.OPTIMIZED:
                optimized_ns = measure[Path.OPTIMIZED, profile](x, y, left_states, right_states, cycle_checksum, optimized_reps)
            else:
                direct_ns = measure[Path.DIRECT, profile](x, y, left_states, right_states, cycle_checksum, direct_reps)
        var written = Float64(written_ns) / Float64(written_reps)
        var optimized = Float64(optimized_ns) / Float64(optimized_reps)
        var direct = Float64(direct_ns) / Float64(direct_reps)
        written_samples.append(written)
        optimized_samples.append(optimized)
        direct_samples.append(direct)
        written_ratios.append(written / optimized)
        direct_ratios.append(optimized / direct)
        all_targets_met = all_targets_met and min(written_ns, min(optimized_ns, direct_ns)) >= TARGET_NS
    var written = summarize(written_samples)
    var optimized = summarize(optimized_samples)
    var direct = summarize(direct_samples)
    comptime data = "quiet" if profile == Profile.QUIET else ("snan_right_first" if profile == Profile.SNAN_RIGHT_FIRST else "snan_right_last")
    print(name, data, shape_name(x), shape_name(y), shape_name(output), output.length(),
          written_reps, optimized_reps, direct_reps,
          written.median, optimized.median, direct.median,
          written.low, written.high, optimized.low, optimized.high, direct.low, direct.high,
          summarize(written_ratios).median, summarize(direct_ratios).median, all_targets_met,
          samples_text(written_samples), samples_text(optimized_samples), samples_text(direct_samples), sep=",")


def scalar_control(left: UInt64, right: UInt64, expected: UInt64) raises:
    var x = jj.Noun(bitcast[DType.float64](left))
    var y = jj.Noun(bitcast[DType.float64](right))
    var wanted = jj.Noun(bitcast[DType.float64](expected))
    same_bits(jj.numpy_minimum(x, y), wanted)
    _ = preflight(x, y)


def controls() raises:
    scalar_control(0x0000000000000000, 0x8000000000000000, 0x8000000000000000)
    scalar_control(0x8000000000000000, 0x0000000000000000, 0x8000000000000000)
    scalar_control(0x0000000000000000, 0x0000000000000000, 0x0000000000000000)
    scalar_control(0x8000000000000000, 0x8000000000000000, 0x8000000000000000)
    scalar_control(0x7ff8000000000011, 0xfff8000000000042, 0x7ff8000000000011)
    scalar_control(0xfff8000000000042, 0x7ff8000000000011, 0xfff8000000000042)
    scalar_control(0x3ff0000000000000, 0xfff8000000000042, 0xfff8000000000042)
    # Left-only signaling inputs may still use the reverse recipe. Right-side
    # signaling inputs cover finite, quiet-NaN and signaling-NaN left values.
    scalar_control(0x7ff0000000000017, 0x3ff0000000000000, 0x7ff8000000000017)
    scalar_control(0x3ff0000000000000, 0xfff0000000000043, 0xfff8000000000043)
    scalar_control(0x7ff8000000000011, 0xfff0000000000043, 0x7ff8000000000011)
    scalar_control(0x7ff0000000000017, 0xfff0000000000043, 0x7ff8000000000017)


def run_pair[profile: Int](
    name: String, left_dims: List[Int], right_dims: List[Int],
    output_dims: List[Int], timed: Bool,
) raises:
    var left_states = quiet_states[False]()
    var regular_right = quiet_states[True]()
    var right_states = regular_right.copy() if profile == Profile.QUIET else signaling_states()
    var x = make_source(left_states, left_dims)
    # Start with a quiet right buffer. Mutation places exactly one sNaN at the
    # selected end, leaving the other right atoms quiet in fallback workloads.
    var y = make_source(regular_right, right_dims)
    run[profile](name, x, y, output_dims, left_states, right_states, timed)


def main() raises:
    comptime root = jj.Expr[PAIR].ast.root
    comptime assert _Verb[PAIR, root].dyadic_recipe >= 0
    comptime assert _Verb[PAIR, root, False, False].dyadic_recipe == -1
    assert_equal(jj.Expr[PAIR].describe(), jj.Expr[PAIR, optimize=False].describe())
    var timed = True
    var args = argv()
    for i in range(1, len(args)):
        if args[i] == "--check":
            timed = False
        else:
            raise Error("usage: minimum_pairs [--check]")
    controls()
    if timed:
        print("case,profile,left_shape,right_shape,output_shape,output_atoms,written_reps,optimized_reps,direct_reps,written_median_ns,optimized_median_ns,direct_median_ns,written_min_ns,written_max_ns,optimized_min_ns,optimized_max_ns,direct_min_ns,direct_max_ns,written_over_optimized_median,optimized_over_direct_median,all_targets_met,written_samples_ns,optimized_samples_ns,direct_samples_ns")
    var cases = 0
    run_pair[Profile.QUIET]("scalar", List[Int](), List[Int](), List[Int](), timed)
    run_pair[Profile.QUIET]("vector32", [32], [32], [32], timed)
    run_pair[Profile.QUIET]("matrix1024", [32, 32], [32, 32], [32, 32], timed)
    run_pair[Profile.QUIET]("left_scalar", List[Int](), [8, 8], [8, 8], timed)
    run_pair[Profile.QUIET]("right_scalar", [8, 8], List[Int](), [8, 8], timed)
    run_pair[Profile.QUIET]("outer_broadcast", [4, 1], [1, 8], [4, 8], timed)
    run_pair[Profile.QUIET]("three_axis_broadcast", [2, 1, 3], [1, 4, 1], [2, 4, 3], timed)
    run_pair[Profile.QUIET]("empty_equal", [0, 3], [0, 3], [0, 3], timed)
    run_pair[Profile.QUIET]("empty_left_scalar", List[Int](), [2, 0, 3], [2, 0, 3], timed)
    run_pair[Profile.QUIET]("empty_right_scalar", [2, 0, 3], List[Int](), [2, 0, 3], timed)
    run_pair[Profile.QUIET]("empty_broadcast", [2, 0, 3], [3], [2, 0, 3], timed)
    cases += 11
    run_pair[Profile.SNAN_RIGHT_FIRST]("scalar", List[Int](), List[Int](), List[Int](), timed)
    run_pair[Profile.SNAN_RIGHT_FIRST]("vector32", [32], [32], [32], timed)
    run_pair[Profile.SNAN_RIGHT_FIRST]("outer_broadcast", [4, 1], [1, 8], [4, 8], timed)
    cases += 3
    run_pair[Profile.SNAN_RIGHT_LAST]("matrix1024", [32, 32], [32, 32], [32, 32], timed)
    run_pair[Profile.SNAN_RIGHT_LAST]("outer_broadcast", [4, 1], [1, 8], [4, 8], timed)
    cases += 2
    assert_equal(cases, EXPECTED_CASES)
    if not timed:
        print("preflight_ok", cases, MUTATIONS, sep=",")
