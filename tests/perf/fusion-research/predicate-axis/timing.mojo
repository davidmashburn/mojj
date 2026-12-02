"""Compare materialization, direct strided lanes and cache-tiled scanning."""

from std.benchmark import keep
from std.memory import bitcast
from std.sys import argv
from std.testing import assert_equal
from std.time import perf_counter_ns

from mojj import Noun
from mojj.numpy_predicates import _Predicate
from mojj.numpy_truth import _Truth
from candidates import Arm, evaluate
from phrases import phrase


@no_inline
def call[arm: Int, p: Int, k: Int](y: Noun) raises -> Noun:
    comptime if arm == Arm.PUBLIC or arm == Arm.MATERIALIZED:
        return phrase[p, k, "_2", arm == Arm.PUBLIC](y)
    else:
        return evaluate[arm, p, k](y, -2)


def measure[arm: Int, p: Int, k: Int](mut y: Noun, expected: Noun, reps: Int) raises -> Int:
    var picked = 0
    var wanted = 0
    var output_length = expected.length()
    var missing = False
    if y.is_float64():
        missing = (bitcast[DType.uint64](y.float_values[0]) & 0x7FFFFFFFFFFFFFFF) > 0x7FF0000000000000
    var start = perf_counter_ns()
    for r in range(reps):
        # Vary one first-row atom without changing any predicate under test.
        if y.is_float64():
            if missing:
                y.float_values[0] = bitcast[DType.float64](UInt64(0x7FF0000000000031) + UInt64(r & 7))
            else:
                y.float_values[0] = -Float64(1 + (r & 7))
        elif y.is_int():
            y.int_values[0] = -1 - (r & 7)
        else:
            y.bool_values[0] = Bool(r & 1)
        var result = call[arm, p, k](y)
        var pos = (r * 23) % output_length
        comptime if k == _Truth.COUNT:
            picked += result.int_values[pos]
            wanted += expected.int_values[pos]
        else:
            picked += Int(result.bool_values[pos])
            wanted += Int(expected.bool_values[pos])
        keep(picked)
    var elapsed = perf_counter_ns() - start
    assert_equal(picked, wanted)
    return elapsed


def repetitions[arm: Int, p: Int, k: Int](mut y: Noun, expected: Noun) raises -> Int:
    var n = 1
    while True:
        var span = measure[arm, p, k](y, expected, n)
        if span >= 125000 or n >= 65536:
            return max(1, min(65536, n * 600000 // max(1, span)))
        n *= 4


def sample[arm: Int, p: Int, k: Int](mut y: Noun, e: Noun, name: String, block: Int, reps: Int) raises:
    var ns = measure[arm, p, k](y, e, reps)
    print(name, y._dimensions[0], y._dimensions[1], y._dimensions[2], block, arm, reps, ns, sep=",")


def trial[p: Int, k: Int, third: Int = Arm.TILED](mut y: Noun, name: String, seed: Int) raises:
    comptime first = Arm.MATERIALIZED if third == Arm.PUBLIC else Arm.EAGER
    var e = call[first, p, k](y)
    for arm_result in [call[Arm.DIRECT, p, k](y), call[third, p, k](y)]:
        assert_equal(arm_result.dims(), e.dims())
        assert_equal(arm_result.bool_values, e.bool_values)
        assert_equal(arm_result.int_values, e.int_values)
    var a = repetitions[first, p, k](y, e)
    var b = repetitions[Arm.DIRECT, p, k](y, e)
    var c = repetitions[third, p, k](y, e)
    # Rotate every variant through first, middle, and last positions twice.
    for block in range(6):
        for offset in range(3):
            var arm = (block + offset + seed) % 3
            if arm == Arm.EAGER:
                sample[first, p, k](y, e, name, block, a)
            elif arm == Arm.DIRECT:
                sample[Arm.DIRECT, p, k](y, e, name, block, b)
            else:
                sample[third, p, k](y, e, name, block, c)


def experiment[third: Int, const_arm: Int](seed: Int, suite: String) raises:
    var shapes: List[List[Int]] = [
        [3, 5, 2],
        [64, 128, 1],
        [16, 256, 4],
        [2, 1024, 16],
        [1, 1024, 256],
        [1, 256, 1024],
        [1, 64, 4096],
        [1, 8, 32768],
        [2, 1, 65536],
    ]
    if suite == "holdout" or suite == "public":
        shapes = [
            [1, 7, 1],
            [7, 9, 1],
            [31, 109, 1],
            [33, 1021, 1],
            [1, 262139, 1],
            [5, 786427, 1],
            [1, 262147, 3],
            [1, 4095, 1024],
            [2, 1021, 1009],
            [1, 1, 65521],
        ]
    elif suite == "stream":
        shapes = [
            [1, 253, 997],
            [2, 512, 1024],
            [1, 1024, 4096],
            [1, 4096, 1024],
            [1, 257, 16384],
            [3, 1019, 503],
            [131, 15, 19],
        ]
    elif suite == "large":
        shapes = [
            [2, 257, 509],
            [1, 512, 4093],
            [1, 1024, 4096],
            [1, 4096, 1024],
            [1, 127, 32768],
            [3, 1009, 127],
        ]
    for dims in shapes:
        var outer = dims[0]
        var rows = dims[1]
        var cols = dims[2]
        var n = outer * rows * cols
        var data = List[Float64](length=n, fill=-1.0)
        var y = Noun.from_owned_float64(data^).with_shape(dims)
        trial[_Predicate.NAN, _Truth.ANY, third](y, "f_any_none", seed)
        trial[_Predicate.SIGN, _Truth.ALL, third](y, "f_all_true", seed)
        trial[_Predicate.FINITE, _Truth.COUNT, third](y, "f_count_all", seed)
        var marker = bitcast[DType.float64](UInt64(0x7FF0000000000031))
        for scenario in range(3):
            for i in range(n):
                y.float_values[i] = -1.0
            for block in range(outer):
                for col in range(cols):
                    var row = 0
                    if scenario == 1:
                        row = rows - 1
                    elif scenario == 2:
                        row = (col * 113 + seed) % rows
                    var dest = (block * rows + row) * cols + col
                    y.float_values[dest] = marker
            var name = "first" if scenario == 0 else ("last" if scenario == 1 else "mixed")
            trial[_Predicate.NAN, _Truth.ANY, third](y, "f_any_" + name, seed)
        var ints = Noun(List[Int](length=n, fill=-1)).with_shape(dims)
        var bools = Noun(List[Bool](length=n, fill=True)).with_shape(dims)
        trial[_Predicate.SIGN, _Truth.ALL, third](ints, "i_all_sign", seed)
        trial[_Predicate.FINITE, _Truth.COUNT, const_arm](ints, "i_count_constant", seed)
        trial[_Predicate.NAN, _Truth.ANY, const_arm](bools, "b_any_constant", seed)


def main() raises:
    var args = argv()
    var seed = Int(args[1])
    var suite = String(args[2]) if len(args) > 2 else "small"
    print("case,outer,extent,inner,block,arm,reps,ns")
    if suite == "holdout":
        experiment[Arm.GUARDED, Arm.GUARDED](seed, suite)
    elif suite == "public":
        experiment[Arm.PUBLIC, Arm.PUBLIC](seed, suite)
    elif suite == "stream":
        experiment[Arm.STREAM, Arm.CONSTANT](seed, suite)
    else:
        experiment[Arm.TILED, Arm.CONSTANT](seed, suite)
