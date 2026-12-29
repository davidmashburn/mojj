"""Paired softplus recipe timings from the Mojj repository root

    pixi run mojo run --fp-mode contract=off -I src tests/perf/phrase-optimizer/softplus.mojo

All preflight comparisons are exact dtype/rank/shape/Float64-bit comparisons
between independently invoked written, optimized, and native paths. This checks
local equivalence. External accuracy and FP exception flags are out of scope.
Special values are untimed. Finite timings cover central, negative-tail,
subnormal-tail and positive-tail inputs, including scalars, vectors and matrices.
Empty timing varies the nonzero dimension of a zero-atom matrix. Every path
includes the same mutation and observable consumption. Calibration is separate
per path. Repetitions contain full 17-input cycles, with a 2 ms sample floor and
an explicit cap. Raw CSV order rotates across paths for nine paired blocks.
"""

from std.benchmark import keep
from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

from mojj import Expr, Noun, scipy_special_softplus


comptime PHRASE = "numpy.negative of scipy.special.log_expit of numpy.negative"
comptime WRITTEN = 0
comptime OPTIMIZED = 1
comptime NATIVE = 2
comptime CENTRAL = 0
comptime NEGATIVE_TAIL = 1
comptime SUBNORMAL_TAIL = 2
comptime POSITIVE_TAIL = 3
comptime EMPTY = 4
comptime MUTATIONS = 17
comptime BLOCKS = 9
comptime TARGET_NS = 2_000_000
comptime MAX_REPS = MUTATIONS * 65_536


@no_inline
def invoke[path: Int](source: Noun) raises -> Noun:
    comptime if path == NATIVE:
        return scipy_special_softplus(source)
    else:
        return Expr[PHRASE, optimize=path == OPTIMIZED].monad(source)


def same_bits(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_float64() and expected.is_float64())
    assert_equal(actual.rank, expected.rank)
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.length(), expected.length())
    for i in range(expected.length()):
        assert_equal(bitcast[DType.uint64](actual.at(i).as_float()),
                     bitcast[DType.uint64](expected.at(i).as_float()))


def check(source: Noun) raises:
    var written = invoke[WRITTEN](source)
    assert_true(written.is_float64())
    assert_equal(written.rank, source.rank)
    assert_equal(written.dims(), source.dims())
    assert_equal(written.length(), source.length())
    same_bits(invoke[OPTIMIZED](source), written)
    same_bits(invoke[NATIVE](source), written)


def preflight() raises:
    var states: List[UInt64] = [
        # Signed zero, minimum subnormal, largest subnormal, minimum normal.
        0x0000000000000000, 0x8000000000000000,
        0x0000000000000001, 0x8000000000000001,
        0x000fffffffffffff, 0x800fffffffffffff,
        0x0010000000000000, 0x8010000000000000,
        # Maximum finite, infinities, signed payload quiet/signaling NaNs.
        0x7fefffffffffffff, 0xffefffffffffffff,
        0x7ff0000000000000, 0xfff0000000000000,
        0x7ff8000000000011, 0xfff8000000000042,
        0x7ff0000000000011, 0xfff0000000000042,
        # Neighbors of the negative-tail underflow and normal/subnormal edges.
        0xc0874910d52d3051, 0xc0874910d52d3052,
        0xc0874910d52d3053, 0xc0874910d52d3054,
        0xc086232bdd7abcd1, 0xc086232bdd7abcd2,
        0xc086232bdd7abcd3, 0xc086232bdd7abcd4,
        # Positive-tail correction and central rounding transition neighbors.
        0x4040a2b23f3bab71, 0x4040a2b23f3bab72,
        0x4040a2b23f3bab73, 0x4040a2b23f3bab74,
        0x3c8fffffffffffff, 0x3c90000000000000,
        0xbc8fffffffffffff, 0xbc90000000000000,
    ]
    var values = List[Float64]()
    for bits in states:
        values.append(bitcast[DType.float64](bits))
    for x in [0.125, 1., 8., 32., 40., 700., 710., 736., 744., 745., 746., 750.]:
        values.append(x)
        values.append(-x)
    for value in values:
        check(Noun(value))
    check(Noun(values))
    check(Noun(values).with_shape([2, len(values) // 2]))
    for dims in [List[Int]([0]), List[Int]([0, 3]), List[Int]([2, 0]), List[Int]([2, 0, 3])]:
        check(Noun(List[Float64]()).with_shape(dims))
    assert_equal(Expr[PHRASE].describe(), Expr[PHRASE, optimize=False].describe())


def input_value[region: Int](i: Int) -> Float64:
    var delta = Float64(i % MUTATIONS - 8) / 4.0
    comptime if region == NEGATIVE_TAIL:
        return -700.0 + delta
    elif region == SUBNORMAL_TAIL:
        return -736.0 + delta
    elif region == POSITIVE_TAIL:
        return 700.0 + delta
    else:
        return delta


def vary[region: Int](mut source: Noun, i: Int):
    comptime if region == EMPTY:
        # Shape remains valid: zero atoms, with a varying observable axis.
        # Direct storage mutation avoids allocating a shape in the timed loop.
        source._dimensions[1] = 1 + i % MUTATIONS
    else:
        var value = input_value[region](i)
        if source.is_scalar():
            source.float_value = value
        else:
            source.float_values[0] = value


def witness(result: Noun) -> UInt64:
    if result.is_scalar():
        return bitcast[DType.uint64](result.float_value)
    if result.length() == 0:
        return UInt64(result._dimensions[1])
    return bitcast[DType.uint64](result.float_values[0])


def measure[region: Int, path: Int](mut source: Noun, reps: Int) raises -> Int:
    var start = perf_counter_ns()
    for i in range(reps):
        vary[region](source, i)
        comptime if region == EMPTY:
            keep(source._dimensions.unsafe_ptr())
        else:
            if source.is_scalar():
                keep(source.float_value)
            else:
                keep(source.float_values.unsafe_ptr())
        var result = invoke[path](source)
        if not result.is_scalar():
            keep(result.float_values.unsafe_ptr())
            keep(result._dimensions.unsafe_ptr())
        keep(witness(result))
    return Int(perf_counter_ns() - start)


def calibrate[region: Int, path: Int](mut source: Noun) raises -> Int:
    var reps = MUTATIONS
    while True:
        var elapsed = measure[region, path](source, reps)
        if elapsed >= TARGET_NS * 2 or reps == MAX_REPS:
            return reps
        reps = min(MAX_REPS, reps * 2)


def sample[region: Int, path: Int](
    mut source: Noun, block: Int, order: Int, mut reps: Int,
) raises:
    var elapsed = measure[region, path](source, reps)
    while elapsed < TARGET_NS and reps < MAX_REPS:
        reps = min(MAX_REPS, reps * 2)
        elapsed = measure[region, path](source, reps)
    comptime name = ("central" if region == CENTRAL else
                     "negative_tail" if region == NEGATIVE_TAIL else
                     "subnormal_tail" if region == SUBNORMAL_TAIL else
                     "positive_tail" if region == POSITIVE_TAIL else "empty")
    comptime method = "written" if path == WRITTEN else ("optimized" if path == OPTIMIZED else "native")
    print(name, source.rank, source.length(), block, order, method, reps,
          elapsed, Float64(elapsed) / Float64(reps), elapsed >= TARGET_NS, sep=",")


def run[region: Int](mut source: Noun) raises:
    check(source)
    var previous = UInt64(0)
    for i in range(MUTATIONS):
        vary[region](source, i)
        check(source)
        var result = invoke[OPTIMIZED](source)
        var current = witness(result)
        assert_true(current != previous)
        previous = current
    var written_reps = calibrate[region, WRITTEN](source)
    var optimized_reps = calibrate[region, OPTIMIZED](source)
    var native_reps = calibrate[region, NATIVE](source)
    for block in range(BLOCKS):
        if block % 3 == 0:
            sample[region, WRITTEN](source, block, 1, written_reps)
            sample[region, OPTIMIZED](source, block, 2, optimized_reps)
            sample[region, NATIVE](source, block, 3, native_reps)
        elif block % 3 == 1:
            sample[region, OPTIMIZED](source, block, 1, optimized_reps)
            sample[region, NATIVE](source, block, 2, native_reps)
            sample[region, WRITTEN](source, block, 3, written_reps)
        else:
            sample[region, NATIVE](source, block, 1, native_reps)
            sample[region, WRITTEN](source, block, 2, written_reps)
            sample[region, OPTIMIZED](source, block, 3, optimized_reps)


def suite[region: Int]() raises:
    var scalar = Noun(input_value[region](0))
    run[region](scalar)
    for dims in [List[Int]([16]), List[Int]([1024]), List[Int]([32, 32]), List[Int]([256, 256])]:
        var n = 1
        for extent in dims:
            n *= extent
        var values = List[Float64](capacity=n)
        for i in range(n):
            values.append(input_value[region](i))
        var source = Noun.from_owned_float64(values^).with_shape(dims)
        run[region](source)


def main() raises:
    preflight()
    print("region,rank,atoms,block,order,method,reps,elapsed_ns,ns_per_call,target_met")
    suite[CENTRAL]()
    suite[NEGATIVE_TAIL]()
    suite[SUBNORMAL_TAIL]()
    suite[POSITIVE_TAIL]()
    var empty = Noun(List[Float64]()).with_shape([0, 1])
    run[EMPTY](empty)
