"""Time seeded integer reductions and scans against their native recipes.

Run from the repository root:
    pixi run mojo run --fp-mode contract=off -I src tests/perf/phrase-optimizer/seeded_scans.mojo

CSV timings include mutation, invocation and consumption of the scalar or
final prefix. Construction and independent wrapping-integer checks are
untimed. Empty arrays are checked without timing because they cannot carry a
mutation. Reference scans are quadratic, so lengths and repetition counts
are deliberately bounded; no axis-specific forms or Float64 inputs are timed.
"""

from std.benchmark import keep
from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

from mojj import Expr, Noun, numpy_cumprod, numpy_cumsum, numpy_prod, numpy_sum


comptime SUM = 0
comptime PROD = 1
comptime CUMSUM = 2
comptime CUMPROD = 3
comptime REFERENCE = 0
comptime OPTIMIZED = 1
comptime NATIVE = 2
comptime MUTATIONS = 4
comptime BLOCKS = 6
comptime MAX_INT64 = Int(0x7fffffffffffffff)

comptime SUM_PHRASE = "(numpy.add insert) of (append bind 0) of ((plus bind 0) of ravel)"
comptime PROD_PHRASE = "(numpy.multiply insert) of (append bind 1) of ((plus bind 0) of ravel)"
comptime CUMSUM_PHRASE = "(((numpy.add insert) of (append bind 0) of ((plus bind 0) of ravel)) prefix) of ravel"
comptime CUMPROD_PHRASE = "(((numpy.multiply insert) of (append bind 1) of ((plus bind 0) of ravel)) prefix) of ravel"


@no_inline
def invoke[recipe: Int, path: Int](source: Noun) raises -> Noun:
    comptime if path == NATIVE:
        comptime if recipe == SUM:
            return numpy_sum(source)
        elif recipe == PROD:
            return numpy_prod(source)
        elif recipe == CUMSUM:
            return numpy_cumsum(source)
        else:
            return numpy_cumprod(source)
    else:
        comptime if recipe == SUM:
            return Expr[SUM_PHRASE, optimize=path == OPTIMIZED].monad(source)
        elif recipe == PROD:
            return Expr[PROD_PHRASE, optimize=path == OPTIMIZED].monad(source)
        elif recipe == CUMSUM:
            return Expr[CUMSUM_PHRASE, optimize=path == OPTIMIZED].monad(source)
        else:
            return Expr[CUMPROD_PHRASE, optimize=path == OPTIMIZED].monad(source)


def make_source[boolean: Bool](n: Int, scalar: Bool) -> Noun:
    comptime if boolean:
        if scalar:
            return Noun(True)
        return Noun(List[Bool](length=n, fill=True))
    else:
        if scalar:
            return Noun(MAX_INT64)
        var values = List[Int](capacity=n)
        for i in range(n):
            # Two large leading atoms overflow both sum and product. Odd
            # tails keep multiplication bijective modulo 2**64, so every
            # first-atom mutation also changes the final product.
            values.append(MAX_INT64 if i < 2 else (2 * i + 1) * (-1 if i % 2 else 1))
        return Noun(values)


def vary[boolean: Bool](mut source: Noun, i: Int):
    comptime if boolean:
        var value = i % 2 != 0
        if source.is_scalar():
            source.bool_value = value
        else:
            source.bool_values[0] = value
    else:
        var value = MAX_INT64 - 2 * (i % MUTATIONS)
        if source.is_scalar():
            source.int_value = value
        else:
            source.int_values[0] = value


def expected_values[recipe: Int, boolean: Bool](source: Noun) -> List[Int]:
    # The oracle calls no Mojj arithmetic, reduction, scan or expression.
    # Unsigned arithmetic defines the modulo-2**64 expected bit pattern.
    var expected = List[Int]()
    var total = UInt64(1 if recipe == PROD or recipe == CUMPROD else 0)
    for i in range(source.length()):
        var atom: Int
        comptime if boolean:
            atom = Int(source.bool_value) if source.is_scalar() else Int(source.bool_values[i])
        else:
            atom = source.int_value if source.is_scalar() else source.int_values[i]
        comptime if recipe == PROD or recipe == CUMPROD:
            total *= UInt64(atom)
        else:
            total += UInt64(atom)
        comptime if recipe == CUMSUM or recipe == CUMPROD:
            expected.append(Int(bitcast[DType.int64](total)))
    comptime if recipe == SUM or recipe == PROD:
        expected.append(Int(bitcast[DType.int64](total)))
    return expected^


def check[recipe: Int](actual: Noun, n: Int, expected: List[Int]) raises:
    assert_true(actual.is_int())
    comptime if recipe == SUM or recipe == PROD:
        assert_true(actual.is_scalar())
        assert_equal(actual.dims(), List[Int]())
        assert_equal(actual.length(), 1)
        assert_equal(actual.int_value, expected[0])
    else:
        assert_true(actual.is_vector())
        assert_equal(actual.dims(), List[Int]([n]))
        assert_equal(actual.length(), len(expected))
        assert_equal(actual.int_values, expected)


def observed[recipe: Int](result: Noun) -> Int:
    comptime if recipe == SUM or recipe == PROD:
        return result.int_value
    else:
        return result.int_values[result.length() - 1]


def check_paths[recipe: Int, boolean: Bool](source: Noun) raises -> Int:
    var expected = expected_values[recipe, boolean](source)
    check[recipe](invoke[recipe, REFERENCE](source), source.length(), expected)
    var compiled = invoke[recipe, OPTIMIZED](source)
    check[recipe](compiled, source.length(), expected)
    check[recipe](invoke[recipe, NATIVE](source), source.length(), expected)
    return observed[recipe](compiled) if source.length() else 0


def check_overflow_anchor[recipe: Int](expected: List[Int]) raises:
    var source = Noun(List[Int]([MAX_INT64, MAX_INT64]))
    # Literal anchors independently check the oracle's signed overflow.
    assert_equal(expected_values[recipe, False](source), expected)
    _ = check_paths[recipe, False](source)


def sample[recipe: Int, boolean: Bool, path: Int](mut source: Noun, reps: Int) raises -> Float64:
    var start = perf_counter_ns()
    for i in range(reps):
        vary[boolean](source, i)
        comptime if boolean:
            if source.is_scalar():
                keep(source.bool_value)
            else:
                keep(source.bool_values.unsafe_ptr())
        else:
            if source.is_scalar():
                keep(source.int_value)
            else:
                keep(source.int_values.unsafe_ptr())
        var result = invoke[recipe, path](source)
        comptime if recipe == CUMSUM or recipe == CUMPROD:
            keep(result.int_values.unsafe_ptr())
        keep(observed[recipe](result))
    return Float64(perf_counter_ns() - start) / Float64(reps)


def repetitions[recipe: Int, boolean: Bool, path: Int](mut source: Noun) raises -> Int:
    # The shortest calls take less than one clock tick. Time enough whole
    # mutation cycles to resolve each path without making the quadratic
    # reference use the native path's much larger repetition count.
    var reps = MUTATIONS
    while reps < 1048576:
        var elapsed = sample[recipe, boolean, path](source, reps) * Float64(reps)
        if elapsed >= 2_000_000.0:
            break
        reps *= 2
    return reps


def run[recipe: Int, boolean: Bool](name: String, n: Int, scalar: Bool = False) raises:
    var source = make_source[boolean](n, scalar)
    if not n:
        _ = check_paths[recipe, boolean](source)
        return
    var previous = 0
    for i in range(MUTATIONS):
        vary[boolean](source, i)
        var witness = check_paths[recipe, boolean](source)
        if i:
            assert_true(witness != previous)
        previous = witness
    var written_reps = repetitions[recipe, boolean, REFERENCE](source)
    var compiled_reps = repetitions[recipe, boolean, OPTIMIZED](source)
    var native_reps = repetitions[recipe, boolean, NATIVE](source)
    for block in range(BLOCKS):
        var written: Float64
        var compiled: Float64
        var native: Float64
        if block % 3 == 0:
            written = sample[recipe, boolean, REFERENCE](source, written_reps)
            compiled = sample[recipe, boolean, OPTIMIZED](source, compiled_reps)
            native = sample[recipe, boolean, NATIVE](source, native_reps)
        elif block % 3 == 1:
            compiled = sample[recipe, boolean, OPTIMIZED](source, compiled_reps)
            native = sample[recipe, boolean, NATIVE](source, native_reps)
            written = sample[recipe, boolean, REFERENCE](source, written_reps)
        else:
            native = sample[recipe, boolean, NATIVE](source, native_reps)
            written = sample[recipe, boolean, REFERENCE](source, written_reps)
            compiled = sample[recipe, boolean, OPTIMIZED](source, compiled_reps)
        assert_true(written > 0 and compiled > 0 and native > 0)
        print(name, "Bool" if boolean else "Int64", source.rank, n, block,
              written_reps, compiled_reps, native_reps, written, compiled, native, sep=",")


def run_all[boolean: Bool](n: Int, scalar: Bool = False) raises:
    run[SUM, boolean]("sum", n, scalar)
    run[PROD, boolean]("prod", n, scalar)
    run[CUMSUM, boolean]("cumsum", n, scalar)
    run[CUMPROD, boolean]("cumprod", n, scalar)


def main() raises:
    check_overflow_anchor[SUM]([-2])
    check_overflow_anchor[PROD]([1])
    check_overflow_anchor[CUMSUM]([MAX_INT64, -2])
    check_overflow_anchor[CUMPROD]([MAX_INT64, 1])
    print("recipe,dtype,input_rank,atoms,block,written_reps,compiled_reps,native_reps,written_ns,compiled_ns,native_ns")
    run_all[True](0)
    run_all[False](0)
    run_all[True](1, True)
    run_all[False](1, True)
    for n in [1, 2, 8, 32, 128, 256]:
        run_all[True](n)
        run_all[False](n)
