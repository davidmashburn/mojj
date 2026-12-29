"""Compare bound angle conversions with their original trees and native words.

Run from the repository root:
    pixi run mojo run --fp-mode contract=off -I src -I tests tests/perf/phrase-optimizer/angles.mojo

CSV rows are raw batches. Timing includes mutation, invocation and consumption;
construction and exact dtype/shape/Float64-bit comparisons are untimed. Each
path calibrates independently to 4 ms for a 2 ms sample target on a 1 us clock.
Repetition counts contain complete mutation cycles and have an explicit cap.
"""

from std.benchmark import keep
from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

from mojj import Expr, Noun, numpy_deg2rad, numpy_rad2deg
from test_reference_expr import same


comptime RADIANS = "times bind 0.017453292519943295"
comptime DEGREES = "times bind 57.29577951308232"
comptime REFERENCE = 0
comptime OPTIMIZED = 1
comptime NATIVE = 2
comptime MUTATIONS = 17
comptime BLOCKS = 9
comptime TARGET_NS = 2_000_000
comptime MAX_REPS = MUTATIONS * 65_536


@no_inline
def invoke[to_radians: Bool, path: Int](source: Noun) raises -> Noun:
    comptime if path == NATIVE:
        comptime if to_radians:
            return numpy_deg2rad(source)
        else:
            return numpy_rad2deg(source)
    else:
        comptime if to_radians:
            return Expr[RADIANS, optimize=path == OPTIMIZED].monad(source)
        else:
            return Expr[DEGREES, optimize=path == OPTIMIZED].monad(source)


def first(source: Noun) -> Float64:
    return source.float_value if source.is_scalar() else source.float_values[0]


def vary(mut source: Noun, i: Int):
    var value = Float64(i % MUTATIONS - 8) / 7.0
    if source.is_scalar():
        source.float_value = value
    else:
        source.float_values[0] = value


def check[to_radians: Bool](source: Noun) raises:
    var expected = invoke[to_radians, REFERENCE](source)
    assert_true(expected.is_float64())
    assert_equal(expected.dims(), source.dims())
    assert_equal(expected.length(), source.length())
    same(invoke[to_radians, OPTIMIZED](source), expected)
    same(invoke[to_radians, NATIVE](source), expected)


def special_values() -> List[Float64]:
    return List[Float64]([
        0., -0., 5e-324, -5e-324,
        2.225073858507201e-308, 2.2250738585072014e-308,
        1.7976931348623157e308, -1.7976931348623157e308,
        3.1375664143845866e306, 3.137566414384587e306,
        bitcast[DType.float64](UInt64(0x7ff0000000000000)),
        bitcast[DType.float64](UInt64(0xfff0000000000000)),
        bitcast[DType.float64](UInt64(0x7ff8000000000011)),
        bitcast[DType.float64](UInt64(0xfff8000000000042)),
        bitcast[DType.float64](UInt64(0x7ff0000000000011)),
        bitcast[DType.float64](UInt64(0xfff0000000000042)),
    ])


def measure[to_radians: Bool, path: Int](mut source: Noun, reps: Int) raises -> Int:
    var start = perf_counter_ns()
    for i in range(reps):
        vary(source, i)
        if source.is_scalar():
            keep(source.float_value)
        else:
            keep(source.float_values.unsafe_ptr())
        var result = invoke[to_radians, path](source)
        if not result.is_scalar():
            keep(result.float_values.unsafe_ptr())
        keep(bitcast[DType.uint64](first(result)))
    return Int(perf_counter_ns() - start)


def calibrate[to_radians: Bool, path: Int](mut source: Noun) raises -> Int:
    var reps = MUTATIONS
    while True:
        var elapsed = measure[to_radians, path](source, reps)
        if elapsed >= TARGET_NS * 2 or reps == MAX_REPS:
            return reps
        reps = min(MAX_REPS, reps * 2)


def sample[to_radians: Bool, path: Int](
    mut source: Noun, block: Int, order: Int, mut reps: Int,
) raises:
    var elapsed = measure[to_radians, path](source, reps)
    # If speed changes after calibration, retain the duration target until capped.
    while elapsed < TARGET_NS and reps < MAX_REPS:
        reps = min(MAX_REPS, reps * 2)
        elapsed = measure[to_radians, path](source, reps)
    comptime name = "deg2rad" if to_radians else "rad2deg"
    comptime method = "reference" if path == REFERENCE else ("optimized" if path == OPTIMIZED else "native")
    print(name, source.rank, source.length(), block, order, method, reps,
          elapsed, Float64(elapsed) / Float64(reps), elapsed >= TARGET_NS, sep=",")


def run[to_radians: Bool](mut source: Noun) raises:
    check[to_radians](source)
    var previous = UInt64(0)
    for i in range(MUTATIONS):
        vary(source, i)
        check[to_radians](source)
        var result = invoke[to_radians, OPTIMIZED](source)
        var witness = bitcast[DType.uint64](first(result))
        assert_true(witness != previous)
        previous = witness
    var reference_reps = calibrate[to_radians, REFERENCE](source)
    var optimized_reps = calibrate[to_radians, OPTIMIZED](source)
    var native_reps = calibrate[to_radians, NATIVE](source)
    for block in range(BLOCKS):
        if block % 3 == 0:
            sample[to_radians, REFERENCE](source, block, 1, reference_reps)
            sample[to_radians, OPTIMIZED](source, block, 2, optimized_reps)
            sample[to_radians, NATIVE](source, block, 3, native_reps)
        elif block % 3 == 1:
            sample[to_radians, OPTIMIZED](source, block, 1, optimized_reps)
            sample[to_radians, NATIVE](source, block, 2, native_reps)
            sample[to_radians, REFERENCE](source, block, 3, reference_reps)
        else:
            sample[to_radians, NATIVE](source, block, 1, native_reps)
            sample[to_radians, REFERENCE](source, block, 2, reference_reps)
            sample[to_radians, OPTIMIZED](source, block, 3, optimized_reps)


def suite[to_radians: Bool]() raises:
    var special = special_values()
    for value in special:
        check[to_radians](Noun(value))
    check[to_radians](Noun(List[Float64]()).with_shape([2, 0, 3]))
    var scalar = Noun(1.)
    run[to_radians](scalar)
    for dims in [List[Int]([16]), List[Int]([32, 32]), List[Int]([16, 64, 64])]:
        var n = 1
        for extent in dims:
            n *= extent
        var values = List[Float64](capacity=n)
        for i in range(n):
            values.append(Float64(i % 53 - 26) / 11.0)
        for i in range(len(special)):
            values[i] = special[i]
        var source = Noun.from_owned_float64(values^).with_shape(dims)
        run[to_radians](source)


def main() raises:
    print("conversion,rank,atoms,block,order,method,reps,elapsed_ns,ns_per_call,target_met")
    suite[True]()
    suite[False]()
