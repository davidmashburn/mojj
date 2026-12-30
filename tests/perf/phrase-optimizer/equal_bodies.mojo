"""Compare the equality body, its optimized expression and direct Equal.dyad.

Use --check for the untimed controls and exact storage checks. Timing also
includes changing both inputs, observing three output bits and discarding
the result. Each batch must reproduce the weighted sum from preflight.
See README.md for the measurement protocol.
"""

from std.benchmark import keep
from std.collections import List
from std.memory import bitcast
from std.sys import argv, size_of
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

import mojj as jj
from mojj._recipes import _RECIPES
from mojj.nouns import NounDType
from mojj.predicates import Equal
from mojj.strings import _Verb


comptime EQUAL_BODY = "(less nor greater) and (and bind ((less bind _) or (__ bind less)))"
comptime MUTATIONS = 32
comptime BLOCKS = 6
comptime TARGET_NS = 2_000_000
comptime MAX_REPS = MUTATIONS * 4096
comptime EXPECTED_CASES = 48
comptime CHECKSUM_SEED = UInt64(0xcbf29ce484222325)
comptime CHECKSUM_FACTOR = UInt64(0x100000001b3)


struct Path:
    comptime WRITTEN = 0
    comptime OPTIMIZED = 1
    comptime NATIVE = 2


@no_inline
def invoke[path: Int](x: jj.Noun, y: jj.Noun) raises -> jj.Noun:
    comptime if path == Path.NATIVE:
        return Equal.dyad(x, y)
    else:
        return jj.Expr[EQUAL_BODY, optimize=path == Path.OPTIMIZED].dyad(x, y)


def atom_bits(source: jj.Noun, i: Int) -> UInt64:
    if source.is_int():
        return bitcast[DType.uint64](Int64(source.int_value if source.is_scalar() else source.int_values[i]))
    elif source.is_float64():
        return bitcast[DType.uint64](source.float_value if source.is_scalar() else source.float_values[i])
    return UInt64(Int(source.bool_value if source.is_scalar() else source.bool_values[i]))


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


def mix_checksum(checksum: UInt64, item: UInt64) -> UInt64:
    # UInt64 arithmetic intentionally wraps. This is a test fingerprint.
    return (checksum ^ item) * CHECKSUM_FACTOR


def storage_checksum(source: jj.Noun) -> UInt64:
    var checksum = mix_checksum(CHECKSUM_SEED, UInt64(source.dtype.tag))
    checksum = mix_checksum(checksum, UInt64(source.rank))
    checksum = mix_checksum(checksum, UInt64(len(source._dimensions)))
    for dim in source._dimensions:
        checksum = mix_checksum(checksum, UInt64(dim))
    checksum = mix_checksum(checksum, bitcast[DType.uint64](Int64(source.int_value)))
    checksum = mix_checksum(checksum, bitcast[DType.uint64](source.float_value))
    checksum = mix_checksum(checksum, UInt64(Int(source.bool_value)))
    checksum = mix_checksum(checksum, UInt64(len(source.int_values)))
    for value in source.int_values:
        checksum = mix_checksum(checksum, bitcast[DType.uint64](Int64(value)))
    checksum = mix_checksum(checksum, UInt64(len(source.float_values)))
    for value in source.float_values:
        checksum = mix_checksum(checksum, bitcast[DType.uint64](value))
    checksum = mix_checksum(checksum, UInt64(len(source.bool_values)))
    for value in source.bool_values:
        checksum = mix_checksum(checksum, UInt64(Int(value)))
    return checksum


def observation(source: jj.Noun) -> UInt64:
    # Changing the first output bit always changes this three-bit tuple.
    if source.length() == 0:
        return UInt64(0)
    return (atom_bits(source, 0)
            + UInt64(2) * atom_bits(source, source.length() // 2)
            + UInt64(4) * atom_bits(source, source.length() - 1))


def preflight(x: jj.Noun, y: jj.Noun) raises -> UInt64:
    var before_x = x.copy()
    var before_y = y.copy()
    var expected = invoke[Path.NATIVE](x, y)
    assert_true(expected.is_bool())
    var written = invoke[Path.WRITTEN](x, y)
    var optimized = invoke[Path.OPTIMIZED](x, y)
    same_storage(written, expected)
    same_storage(optimized, expected)
    var checksum = storage_checksum(expected)
    assert_equal(storage_checksum(written), checksum)
    assert_equal(storage_checksum(optimized), checksum)
    same_storage(x, before_x)
    same_storage(y, before_y)
    assert_equal(storage_checksum(x), storage_checksum(before_x))
    assert_equal(storage_checksum(y), storage_checksum(before_y))
    var witness = observation(expected)
    assert_equal(observation(written), witness)
    assert_equal(observation(optimized), witness)
    return witness


def mutation_values(dtype: NounDType, right: Bool) -> jj.Noun:
    if dtype == NounDType.INT:
        if right:
            return jj.Noun(List[Int]([
                0, 1, 1, 1, Int.MIN, Int.MAX, 9_007_199_254_740_992,
                9_007_199_254_740_993, 9_007_199_254_740_992,
                -9_007_199_254_740_992, 4_294_967_295, 4_294_967_295,
                -4_294_967_295, 7, 7, 4,
                0, -1, 1, Int.MAX, Int.MIN, 9_007_199_254_740_993,
                -9_007_199_254_740_993, 2, 9_007_199_254_740_991,
                9_007_199_254_740_992, 9_007_199_254_740_993,
                -9_007_199_254_740_993, Int.MIN, Int.MAX, 1, -1,
            ]))
        return jj.Noun(List[Int]([
            0, 0, 1, -1, Int.MIN, Int.MAX, 9_007_199_254_740_991,
            9_007_199_254_740_992, 9_007_199_254_740_993,
            -9_007_199_254_740_993, 4_294_967_295, 4_294_967_296,
            -4_294_967_296, 7, -7, 3,
            0, 1, -1, Int.MIN, Int.MAX, 9_007_199_254_740_993,
            -9_007_199_254_740_993, 3, 9_007_199_254_740_991,
            9_007_199_254_740_992, 9_007_199_254_740_994,
            -9_007_199_254_740_992, Int.MIN, Int.MAX, 0, 0,
        ]))
    if dtype == NounDType.BOOL:
        var values = List[Bool](capacity=MUTATIONS)
        for i in range(MUTATIONS):
            values.append((i % 4 >= 2) if right else (i % 2 == 1))
        return jj.Noun(values)
    var bits: List[UInt64] = [
        0x0000000000000000, 0x8000000000000000,
        0x3ff0000000000000, 0xbff0000000000000,
        0xfff0000000000000, 0x7ff0000000000000,
        0x7fefffffffffffff, 0xffefffffffffffff,
        0x0000000000000001, 0x8000000000000001,
        0x000fffffffffffff, 0x800fffffffffffff,
        0x0010000000000000, 0x8010000000000000,
        0x7ff8000000000011, 0xfff8000000000042,
        0x7ff0000000000017, 0xfff0000000000043,
        0x3ff00000000000ff, 0x3ff0000000000100,
        0xbff00000000000ff, 0xbff0000000000100,
        0x3ff0000000000000, 0x3ff0000000000000,
        0x433fffffffffffff, 0x4340000000000000,
        0x4340000000000001, 0xc340000000000000,
        0xc3e0000000000000, 0x43e0000000000000,
        0x3feffffffffffe01, 0x3feffffffffffe00,
    ]
    if right:
        bits = [
            0x8000000000000000, 0x3ff0000000000000,
            0x3ff0000000000000, 0x3ff0000000000000,
            0xfff0000000000000, 0x7ff0000000000000,
            0x7ff0000000000000, 0xffefffffffffffff,
            0x0000000000000000, 0x8000000000000001,
            0x000fffffffffffff, 0x8000000000000000,
            0x0010000000000000, 0x8010000000000000,
            0x7ff8000000000011, 0x7ff8000000000042,
            0x7ff0000000000017, 0xfff0000000000043,
            0x3ff0000000000000, 0x3ff0000000000000,
            0xbff0000000000000, 0xbff0000000000000,
            0x3ff00000000000ff, 0x3ff0000000000100,
            0x433fffffffffffff, 0x4340000000000000,
            0x4340000000000000, 0xc340000000000000,
            0xc3e0000000000000, 0x43e0000000000000,
            0x3ff0000000000000, 0x3ff0000000000000,
        ]
    var values = List[Float64](capacity=len(bits))
    for raw in bits:
        values.append(bitcast[DType.float64](raw))
    return jj.Noun.from_owned_float64(values^)


def make_source(states: jj.Noun, dims: List[Int]) raises -> jj.Noun:
    var n = 1
    for extent in dims:
        n *= extent
    if states.is_int():
        var values = List[Int](capacity=n)
        for i in range(n):
            values.append(states.int_values[i % MUTATIONS])
        return jj.Noun(values).with_shape(dims)
    elif states.is_bool():
        var values = List[Bool](capacity=n)
        for i in range(n):
            values.append(states.bool_values[i % MUTATIONS])
        return jj.Noun(values).with_shape(dims)
    var values = List[Float64](capacity=n)
    for i in range(n):
        values.append(states.float_values[i % MUTATIONS])
    return jj.Noun.from_owned_float64(values^).with_shape(dims)


def vary(mut source: jj.Noun, states: jj.Noun, state: Int):
    if source.is_int():
        if source.is_scalar():
            source.int_value = states.int_values[state]
        else:
            source.int_values[0] = states.int_values[state]
    elif source.is_float64():
        if source.is_scalar():
            source.float_value = states.float_values[state]
        else:
            source.float_values[0] = states.float_values[state]
    else:
        if source.is_scalar():
            source.bool_value = states.bool_values[state]
        else:
            source.bool_values[0] = states.bool_values[state]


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


def measure[path: Int](
    mut x: jj.Noun, mut y: jj.Noun, left_states: jj.Noun,
    right_states: jj.Noun, cycle_checksum: UInt64, reps: Int,
    mut batch_checksum: UInt64,
) raises -> Int:
    assert_true(reps >= MUTATIONS and reps % MUTATIONS == 0)
    batch_checksum = UInt64(0)
    var start = perf_counter_ns()
    for i in range(reps):
        var state = i % MUTATIONS
        vary(x, left_states, state)
        vary(y, right_states, state)
        consume(x)
        consume(y)
        var result = invoke[path](x, y)
        consume(result)
        batch_checksum += UInt64(state + 1) * observation(result)
    var elapsed = Int(perf_counter_ns() - start)
    keep(batch_checksum)
    assert_equal(batch_checksum, cycle_checksum * UInt64(reps // MUTATIONS))
    return elapsed


def calibrate[path: Int](
    mut x: jj.Noun, mut y: jj.Noun, left_states: jj.Noun,
    right_states: jj.Noun, cycle_checksum: UInt64,
) raises -> Int:
    var reps = MUTATIONS
    var checksum = UInt64(0)
    while True:
        var elapsed = measure[path](x, y, left_states, right_states, cycle_checksum, reps, checksum)
        if elapsed >= TARGET_NS * 2 or reps == MAX_REPS:
            return reps
        reps = min(MAX_REPS, reps * 2)


def shape_name(source: jj.Noun) -> String:
    if source.is_scalar():
        return "scalar"
    var dims = source.dims()
    var name = String(dims[0])
    for i in range(1, len(dims)):
        name += "x" + String(dims[i])
    return name^


def sample[path: Int](
    name: String, mut x: jj.Noun, mut y: jj.Noun, output: jj.Noun,
    left_states: jj.Noun, right_states: jj.Noun, cycle_checksum: UInt64,
    block: Int, order: Int, mut reps: Int,
) raises:
    var checksum = UInt64(0)
    var elapsed = measure[path](x, y, left_states, right_states, cycle_checksum, reps, checksum)
    while elapsed < TARGET_NS and reps < MAX_REPS:
        reps = min(MAX_REPS, reps * 2)
        elapsed = measure[path](x, y, left_states, right_states, cycle_checksum, reps, checksum)
    comptime method = "written" if path == Path.WRITTEN else ("optimized" if path == Path.OPTIMIZED else "native")
    print(name, x.dtype.describe(), y.dtype.describe(), output.dtype.describe(),
          shape_name(x), shape_name(y), shape_name(output),
          x.length(), y.length(), output.length(), MUTATIONS, block, order,
          method, reps, elapsed, Float64(elapsed) / Float64(reps),
          elapsed >= TARGET_NS, cycle_checksum, checksum, sep=",")


def run(
    name: String, mut x: jj.Noun, mut y: jj.Noun,
    left_states: jj.Noun, right_states: jj.Noun, timed: Bool,
) raises:
    assert_equal(left_states.length(), MUTATIONS)
    assert_equal(right_states.length(), MUTATIONS)
    assert_true(x.length() > 0 and y.length() > 0)
    var output = Equal.dyad(x, y)
    var cycle_checksum = UInt64(0)
    var first = UInt64(0)
    var changed = False
    for state in range(MUTATIONS):
        vary(x, left_states, state)
        vary(y, right_states, state)
        assert_equal(atom_bits(x, 0), atom_bits(left_states, state))
        assert_equal(atom_bits(y, 0), atom_bits(right_states, state))
        var witness = preflight(x, y)
        if state == 0:
            first = witness
        else:
            changed = changed or witness != first
        cycle_checksum += UInt64(state + 1) * witness
    assert_true(changed)
    if not timed:
        return
    var written_reps = calibrate[Path.WRITTEN](x, y, left_states, right_states, cycle_checksum)
    var optimized_reps = calibrate[Path.OPTIMIZED](x, y, left_states, right_states, cycle_checksum)
    var native_reps = calibrate[Path.NATIVE](x, y, left_states, right_states, cycle_checksum)
    for block in range(BLOCKS):
        var first_path = block % 3
        var step = 1 if block < 3 else 2
        for order in range(3):
            var path = (first_path + order * step) % 3
            if path == Path.WRITTEN:
                sample[Path.WRITTEN](name, x, y, output, left_states, right_states, cycle_checksum, block, order + 1, written_reps)
            elif path == Path.OPTIMIZED:
                sample[Path.OPTIMIZED](name, x, y, output, left_states, right_states, cycle_checksum, block, order + 1, optimized_reps)
            else:
                sample[Path.NATIVE](name, x, y, output, left_states, right_states, cycle_checksum, block, order + 1, native_reps)


def scalar_control(x: jj.Noun, y: jj.Noun, wanted: Bool) raises:
    for reverse in [False, True]:
        var left = y.copy() if reverse else x.copy()
        var right = x.copy() if reverse else y.copy()
        same_storage(Equal.dyad(left, right), jj.Noun(wanted))
        assert_equal(preflight(left, right), UInt64(7 if wanted else 0))


def diagnostic[path: Int](x: jj.Noun, y: jj.Noun) -> String:
    try:
        _ = invoke[path](x, y)
    except error:
        return String(error)
    return ""


def controls() raises:
    scalar_control(jj.Noun(False), jj.Noun(0), True)
    scalar_control(jj.Noun(True), jj.Noun(1.), True)
    scalar_control(jj.Noun(True), jj.Noun(2), False)
    scalar_control(jj.Noun(Int.MIN), jj.Noun(Int.MIN), True)
    scalar_control(jj.Noun(Int.MAX), jj.Noun(Int.MAX), True)
    scalar_control(jj.Noun(Int.MIN), jj.Noun(Int.MAX), False)
    scalar_control(jj.Noun(Int.MAX), jj.Noun(Int.MAX - 1), False)
    scalar_control(jj.Noun(9_007_199_254_740_992), jj.Noun(9_007_199_254_740_993), False)
    scalar_control(jj.Noun(9_007_199_254_740_993), jj.Noun(9_007_199_254_740_992.), True)
    scalar_control(jj.Noun(Int.MAX), jj.Noun(Float64(Int.MAX)), True)
    scalar_control(jj.Noun(Int.MIN), jj.Noun(Float64(Int.MIN)), True)
    scalar_control(jj.Noun(0.), jj.Noun(-0.), True)
    for raw in [UInt64(0x3feffffffffffe01), UInt64(0x3ff00000000000ff)]:
        var value = bitcast[DType.float64](raw)
        scalar_control(jj.Noun(1.), jj.Noun(value), True)
        scalar_control(jj.Noun(-1.), jj.Noun(-value), True)
    for raw in [UInt64(0x3feffffffffffe00), UInt64(0x3feffffffffffdff),
                UInt64(0x3ff0000000000100), UInt64(0x3ff0000000000101)]:
        var value = bitcast[DType.float64](raw)
        scalar_control(jj.Noun(1.), jj.Noun(value), False)
        scalar_control(jj.Noun(-1.), jj.Noun(-value), False)
    for raw in [UInt64(0x0000000000000001), UInt64(0x8000000000000001),
                UInt64(0x000fffffffffffff), UInt64(0x800fffffffffffff),
                UInt64(0x0010000000000000), UInt64(0x8010000000000000),
                UInt64(0x7fefffffffffffff), UInt64(0xffefffffffffffff),
                UInt64(0x7ff0000000000000), UInt64(0xfff0000000000000)]:
        var value = jj.Noun(bitcast[DType.float64](raw))
        scalar_control(value, value, True)
        scalar_control(jj.Noun(0.), value, False)
    for raw in [UInt64(0x7ff8000000000011), UInt64(0xfff8000000000042),
                UInt64(0x7ff0000000000017), UInt64(0xfff0000000000043)]:
        var value = jj.Noun(bitcast[DType.float64](raw))
        scalar_control(value, value, False)
        scalar_control(jj.Noun(1.), value, False)
        scalar_control(jj.Noun(Int.MAX), value, False)
    var prefix = jj.Noun(List[Int]([1, 2]))
    var matrix = jj.Noun(List[Int]([1, 1, 2, 2, 2, 3])).with_shape([2, 3])
    var mask = jj.Noun(List[Bool]([True, True, False, True, True, False])).with_shape([2, 3])
    same_storage(Equal.dyad(prefix, matrix), mask)
    _ = preflight(prefix, matrix)
    _ = preflight(matrix, prefix)
    for left in [NounDType.INT, NounDType.FLOAT64, NounDType.BOOL]:
        var left_states = mutation_values(left, False)
        for right in [NounDType.INT, NounDType.FLOAT64, NounDType.BOOL]:
            var right_states = mutation_values(right, True)
            for dims in [List[Int]([0]), List[Int]([0, 3]), List[Int]([2, 0]), List[Int]([2, 0, 3])]:
                var x = make_source(left_states, dims)
                var y = make_source(right_states, dims)
                _ = preflight(x, y)
                _ = preflight(x, make_source(right_states, List[Int]()))
                _ = preflight(make_source(left_states, List[Int]()), y)
            _ = preflight(make_source(left_states, [2]), make_source(right_states, [2, 0, 3]))
            _ = preflight(make_source(left_states, [2, 0, 3]), make_source(right_states, [2]))
    var triple = jj.Noun(List[Int]([1, 2, 3]))
    for reverse in [False, True]:
        var x = triple.copy() if reverse else prefix.copy()
        var y = prefix.copy() if reverse else triple.copy()
        var message = diagnostic[Path.WRITTEN](x, y)
        assert_true(message != "")
        assert_equal(diagnostic[Path.OPTIMIZED](x, y), message)
        # The compiled phrase retains the written expression's diagnostic.
        # A direct primitive may encounter the same disagreement in a
        # different argument order, so require failure without its wording.
        assert_true(diagnostic[Path.NATIVE](x, y) != "")


def run_pair(
    name: String, left: NounDType, right: NounDType,
    left_dims: List[Int], right_dims: List[Int], timed: Bool,
) raises:
    var left_states = mutation_values(left, False)
    var right_states = mutation_values(right, True)
    var x = make_source(left_states, left_dims)
    var y = make_source(right_states, right_dims)
    run(name, x, y, left_states, right_states, timed)


def main() raises:
    comptime assert size_of[Int]() == size_of[Int64]()
    comptime root = jj.Expr[EQUAL_BODY].ast.root
    comptime Optimized = _Verb[EQUAL_BODY, root]
    comptime Written = _Verb[EQUAL_BODY, root, False, False]
    comptime assert Optimized.dyadic_recipe >= 0
    comptime assert _RECIPES[Optimized.dyadic_recipe].word == "equal"
    comptime assert Optimized.recipe == -1
    comptime assert Written.dyadic_recipe == -1
    assert_equal(jj.Expr[EQUAL_BODY].describe(), jj.Expr[EQUAL_BODY, optimize=False].describe())
    var timed = True
    var args = argv()
    for i in range(1, len(args)):
        if args[i] == "--check":
            timed = False
        else:
            raise Error("usage: equal_bodies [--check]")
    controls()
    if timed:
        print("case,left_dtype,right_dtype,output_dtype,left_shape,right_shape,output_shape,left_atoms,right_atoms,output_atoms,mutation_states,block,order,method,reps,elapsed_ns,ns_per_call,target_met,cycle_checksum,batch_checksum")
    var cases = 0
    for left in [NounDType.INT, NounDType.FLOAT64, NounDType.BOOL]:
        for right in [NounDType.INT, NounDType.FLOAT64, NounDType.BOOL]:
            run_pair("vector32", left, right, [32], [32], timed)
            run_pair("scalar", left, right, List[Int](), List[Int](), timed)
            run_pair("left_prefix", left, right, [4], [4, 2, 3], timed)
            run_pair("right_prefix", left, right, [4, 2, 3], [4], timed)
            cases += 4
            if left != right:
                continue
            run_pair("matrix1024", left, right, [32, 32], [32, 32], timed)
            run_pair("matrix16384", left, right, [64, 256], [64, 256], timed)
            run_pair("left_scalar", left, right, List[Int](), [8, 8], timed)
            run_pair("right_scalar", left, right, [8, 8], List[Int](), timed)
            cases += 4
    assert_equal(cases, EXPECTED_CASES)
    if not timed:
        print("preflight_ok", cases, MUTATIONS, sep=",")
