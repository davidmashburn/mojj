"""Time the root recipe with optimized children on both paths.

See the adjacent README for commands. Add --check for preflight alone.
Both paths retain optimized children. Preflight checks every active atom bit,
dtype/shape, and unchanged input across four matched mutation states. Timed
checksums observe first/middle/last atoms. Empty results have a zero witness.
Repeated batches and individually timed alternating calls are separate methods.
Alternating uses equal AB/BA pairs. Blocks reverse the initial order. Individual
clock reads add overhead, so compare methods separately. Raw CSV times include
mutation, no-inline invocation, allocation, observation, and result destruction.
Calibration shares one capped call count. target_met describes retained samples.
These hot timings exclude compilation and floating-point flag checks.
"""
from std.benchmark import keep
from std.collections import List
from std.memory import bitcast
from std.sys import argv
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

import mojj as jj
from mojj.strings import _Verb


comptime LOG_SUITE = "--log"
comptime DIFF_SUITE = "--diff"
comptime MIN_SUITE = "--min"
comptime REDUCTION_SUITE = "--reductions"
comptime WHOLE_MEAN = "numpy.sum divide (tally of ravel)"
comptime VARIANCE = "numpy.mean of square of (right minus numpy.mean)"
comptime AREA = "(numpy.sum of (halve of (behead plus curtail))) rank 1"
comptime MINIMUM = "((min insert) numpy.copysign ((min insert) of (1.0 bind numpy.copysign))) of ravel"
comptime LOG = "(numpy.minimum bind (negate 0.0)) minus (numpy.log1p of numpy.exp of numpy.negative of numpy.absolute)"
comptime DIFF = "(behead minus curtail) rank 1"
comptime BOOL_DIFF = "(behead unequal curtail) rank 1"
comptime NUMERIC_DIFF = "(behead numpy.subtract curtail) rank 1"
comptime STATES = 4
comptime BLOCKS = 6
comptime TARGET_NS = 1_000_000
comptime MAX_REPS = 65536


@no_inline
def invoke[phrase: StringLiteral, root_on: Bool](y: jj.Noun) raises -> jj.Noun:
    comptime V = _Verb[phrase, jj.Expr[phrase].ast.root]
    comptime if root_on:
        return V.monad(y)
    else:
        return V._generic_monad(y)


def bits(y: jj.Noun, i: Int) -> UInt64:
    if y.is_bool():
        return UInt64(y.bool_value if y.is_scalar() else y.bool_values[i])
    if y.is_int():
        return bitcast[DType.uint64](Int64(y.int_values[i]))
    return bitcast[DType.uint64](y.float_value if y.is_scalar() else y.float_values[i])


def same(a: jj.Noun, b: jj.Noun) raises:
    assert_true(a.dtype == b.dtype)
    assert_equal(a.rank, b.rank)
    assert_equal(a.dims(), b.dims())
    assert_equal(a.length(), b.length())
    for i in range(a.length()):
        assert_equal(bits(a, i), bits(b, i))


def pin(y: jj.Noun):
    keep(y.int_values.unsafe_ptr())
    keep(y.float_values.unsafe_ptr())
    keep(y.bool_values.unsafe_ptr())
    keep(y._dimensions.unsafe_ptr())
    if y.is_scalar():
        keep(bits(y, 0))


def witness(y: jj.Noun) -> UInt64:
    if y.length() == 0:
        return UInt64(0)
    return bits(y, 0) + UInt64(2) * bits(y, y.length() // 2) + UInt64(4) * bits(y, y.length() - 1)


def vary(mut y: jj.Noun, state: Int):
    if y.length() == 0:
        return
    if y.is_bool():
        y.bool_values[0] = Bool(state & 1)
    elif y.is_int():
        y.int_values[0] = state - 2
    elif y.is_scalar():
        y.float_value = -0.0 if state == 0 else Float64(state - 2) / 2.
    else:
        y.float_values[0] = -0.0 if state == 0 else Float64(state - 2) / 2.


def measure[phrase: StringLiteral, root_on: Bool](
    mut y: jj.Noun, reps: Int, offset: Int, wanted: UInt64,
) raises -> Int:
    var checksum = UInt64(0)
    var start = perf_counter_ns()
    for i in range(reps):
        vary(y, (i + offset) % STATES)
        pin(y)
        var result = invoke[phrase, root_on](y)
        pin(result)
        checksum += witness(result)
    var elapsed = Int(perf_counter_ns() - start)
    keep(checksum)
    assert_equal(checksum, wanted)
    return elapsed


def pair[phrase: StringLiteral](
    mut y: jj.Noun, states: List[UInt64], cycle: UInt64, reps: Int,
    alternating: Bool, reverse: Bool,
) raises -> Tuple[Int, Int]:
    var off = 0
    var on = 0
    var batches = reps if alternating else 1
    var calls = 1 if alternating else reps
    for i in range(batches):
        var state = i % STATES if alternating else 0
        var wanted = states[state] if alternating else cycle * UInt64(reps // STATES)
        if Bool(i & 1) != reverse:
            on += measure[phrase, True](y, calls, state, wanted)
            off += measure[phrase, False](y, calls, state, wanted)
        else:
            off += measure[phrase, False](y, calls, state, wanted)
            on += measure[phrase, True](y, calls, state, wanted)
    return off, on


def run[phrase: StringLiteral](name: String, var y: jj.Noun, timed: Bool) raises:
    comptime V = _Verb[phrase, jj.Expr[phrase].ast.root]
    assert_true(V.recipe >= 0)  # Reject measurements of a missing root shortcut.
    var dims = y.dims()
    comptime if phrase == MINIMUM or phrase == WHOLE_MEAN or phrase == VARIANCE:
        dims = List[Int]()
    elif phrase == AREA:
        _ = dims.pop()
    elif phrase != LOG:
        dims[len(dims) - 1] = max(0, dims[len(dims) - 1] - 1)
    var output_atoms = 1
    for d in dims:
        output_atoms *= d
    var states = List[UInt64](capacity=STATES)
    var cycle = UInt64(0)
    for state in range(STATES):
        vary(y, state)
        var before = y.copy()
        var off = invoke[phrase, False](y)
        same(y, before)
        var on = invoke[phrase, True](y)
        same(y, before)
        assert_true(off.dtype == y.dtype)
        same(on, off)
        assert_equal(off.rank, len(dims))
        assert_equal(off.dims(), dims)
        assert_equal(off.length(), output_atoms)
        states.append(witness(off))
        cycle += states[state]
    if not timed:
        return
    var reps = STATES
    while True:
        var sample = pair[phrase](y, states, cycle, reps, False, False)
        if min(sample[0], sample[1]) >= 2 * TARGET_NS or reps == MAX_REPS:
            break
        reps *= 2
    var dtype = "bool" if y.is_bool() else ("i64" if y.is_int() else "f64")
    for block in range(BLOCKS):
        for slot in range(2):
            var alternating = Bool((slot + block // 3 + (block % 3) // 2) % 2)
            var reverse = Bool(block & 1)
            var ns = pair[phrase](y, states, cycle, reps, alternating, reverse)
            print(name, dtype, y.rank, y.length(),
                  "alternating" if alternating else "repeated", block,
                  "root_on" if reverse else "root_off", reps, ns[0], ns[1],
                  min(ns[0], ns[1]) >= TARGET_NS, sep=",")


def source[boolean: Bool](dims: List[Int], last_nan: Bool = False) raises -> jj.Noun:
    var n = 1
    for d in dims:
        n *= d
    comptime if boolean:
        var values = List[Bool](capacity=n)
        for i in range(n):
            values.append(Bool((i * 13) % 17 < 8))
        return jj.Noun(values).with_shape(dims)
    else:
        var values = List[Float64](capacity=n)
        for i in range(n):
            values.append(Float64((i * 37) % 257 - 128) / 16.)
        if last_nan:
            values[n - 1] = bitcast[DType.float64](UInt64(0x7ff8000000000042))
        return jj.Noun.from_owned_float64(values^).with_shape(dims)


def differences(name: String, dims: List[Int], timed: Bool) raises:
    run[DIFF]("checked_" + name, source[False](dims), timed)
    run[BOOL_DIFF]("changed_" + name, source[True](dims), timed)
    run[NUMERIC_DIFF]("numeric_" + name, source[False](dims), timed)
    var values = List[Int]()
    var n = 1
    for d in dims:
        n *= d
    for i in range(n):
        values.append((i * 37) % 257 - 128)
    # The same integer inputs exercise wrapping and the checked fallback.
    var integers = jj.Noun(values^).with_shape(dims)
    run[NUMERIC_DIFF]("numeric_" + name, integers.copy(), timed)
    run[DIFF]("checked_" + name, integers^, timed)


def reductions(name: String, dims: List[Int], timed: Bool, last_nan: Bool = False) raises:
    var y = source[False](dims, last_nan)
    run[WHOLE_MEAN]("mean_" + name, y.copy(), timed)
    run[VARIANCE]("variance_" + name, y.copy(), timed)
    if len(dims):
        run[AREA]("area_" + name, y^, timed)


def main() raises:
    var suite = String(LOG_SUITE)
    var timed = True
    var args = argv()
    for i in range(1, len(args)):
        if (args[i] == DIFF_SUITE or args[i] == LOG_SUITE
            or args[i] == MIN_SUITE or args[i] == REDUCTION_SUITE):
            suite = String(args[i])
        elif args[i] == "--check":
            timed = False
        else:
            raise Error("usage: shortcuts [--log|--diff|--min|--reductions] [--check]")
    if timed:
        print("case,dtype,rank,input_atoms,method,block,initial_first,calls_per_path,root_bypass_ns,root_enabled_ns,target_met")
    if suite == REDUCTION_SUITE:
        reductions("scalar", List[Int](), timed)
        for n in [0, 1, 8, 129, 1024, 65536]:
            reductions("vector" + String(n), [n], timed)
        reductions("rows4x128", [4, 128], timed)
        reductions("rows512x128", [512, 128], timed)
        reductions("last_nan1024", [1024], timed, True)
    elif suite == MIN_SUITE:
        run[MINIMUM]("min_scalar", source[False](List[Int]()), timed)
        for n in [1, 8, 1024, 65536]:
            run[MINIMUM]("min_vector" + String(n), source[False]([n]), timed)
        run[MINIMUM]("min_rows4x128", source[False]([4, 128]), timed)
        for n in [8, 1024]:
            run[MINIMUM]("min_last_nan" + String(n), source[False]([n], True), timed)
    elif suite == DIFF_SUITE:
        for n in [0, 1, 8, 1024]:
            differences("vector" + String(n), [n], timed)
        for width in [1, 8, 128]:
            differences("rows4x" + String(width), [4, width], timed)
    else:
        run[LOG]("log_scalar", source[False](List[Int]()), timed)
        for n in [8, 1024]:
            run[LOG]("log_vector" + String(n), source[False]([n]), timed)
            run[LOG]("log_last_nan" + String(n), source[False]([n], True), timed)
    if not timed:
        print("preflight_ok", suite[byte=2:], sep=",")
