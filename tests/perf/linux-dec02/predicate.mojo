"""Disposable paired public subset of ../fusion-research/predicate-axis/timing.mojo."""

from std.benchmark import keep
from std.memory import bitcast
from std.sys import argv
from std.testing import assert_equal
from std.time import perf_counter_ns

from mojj import Noun
from mojj.numpy_predicates import _Predicate
from mojj.numpy_truth import _Truth
from phrases import phrase


@no_inline
def call[fused: Bool, p: Int, k: Int](y: Noun) raises -> Noun:
    return phrase[p, k, "_2", fused](y)


def measure[fused: Bool, p: Int, k: Int](mut y: Noun, expected: Noun, reps: Int) raises -> Tuple[Int, Int, Int]:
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
        var result = call[fused, p, k](y)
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
    return elapsed, picked, wanted


def repetitions[fused: Bool, p: Int, k: Int](mut y: Noun, expected: Noun) raises -> Int:
    var n = 1
    while True:
        var span = measure[fused, p, k](y, expected, n)[0]
        if span >= 125000 or n >= 65536:
            return max(1, min(65536, n * 600000 // max(1, span)))
        n *= 4


def sample[fused: Bool, p: Int, k: Int](mut y: Noun, e: Noun, name: String, block: Int, reps: Int) raises:
    var ns, sink, wanted = measure[fused, p, k](y, e, reps)
    print(name, y._dimensions[0], y._dimensions[1], y._dimensions[2], block, "composed" if fused else "separate", reps, ns, sink, wanted, sep=",")


def trial[p: Int, k: Int](mut y: Noun, name: String, seed: Int, check_only: Bool) raises:
    var e = call[False, p, k](y)
    var actual = call[True, p, k](y)
    assert_equal(actual.dtype == e.dtype, True)
    assert_equal(actual.dims(), e.dims())
    assert_equal(actual.bool_values, e.bool_values)
    assert_equal(actual.int_values, e.int_values)
    if check_only:
        return
    var a = repetitions[False, p, k](y, e)
    var b = repetitions[True, p, k](y, e)
    for block in range(8):
        if (block + seed) % 2:
            sample[True, p, k](y, e, name, block, b)
            sample[False, p, k](y, e, name, block, a)
        else:
            sample[False, p, k](y, e, name, block, a)
            sample[True, p, k](y, e, name, block, b)


def experiment(seed: Int, check_only: Bool) raises:
    # Exact public-suite M4 geometries: two contiguous and two strided.
    var shapes: List[List[Int]] = [
        [1, 7, 1], [33, 1021, 1], [1, 262147, 3], [1, 4095, 1024],
    ]
    if check_only:
        shapes = [[1, 7, 1], [3, 5, 2]]
    for dims in shapes:
        var outer = dims[0]
        var rows = dims[1]
        var cols = dims[2]
        var n = outer * rows * cols
        var data = List[Float64](length=n, fill=-1.0)
        var y = Noun.from_owned_float64(data^).with_shape(dims)
        trial[_Predicate.NAN, _Truth.ANY](y, "f_any_none", seed, check_only)
        trial[_Predicate.SIGN, _Truth.ALL](y, "f_all_true", seed, check_only)
        trial[_Predicate.FINITE, _Truth.COUNT](y, "f_count_all", seed, check_only)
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
            trial[_Predicate.NAN, _Truth.ANY](y, "f_any_" + name, seed, check_only)
        var ints = Noun(List[Int](length=n, fill=-1)).with_shape(dims)
        var bools = Noun(List[Bool](length=n, fill=True)).with_shape(dims)
        trial[_Predicate.SIGN, _Truth.ALL](ints, "i_all_sign", seed, check_only)
        trial[_Predicate.FINITE, _Truth.COUNT](ints, "i_count_constant", seed, check_only)
        trial[_Predicate.NAN, _Truth.ANY](bools, "b_any_constant", seed, check_only)


def main() raises:
    var args = argv()
    var check_only = len(args) > 1 and args[1] == "check"
    print("case,outer,extent,inner,block,arm,reps,ns,sink,wanted")
    experiment(47, check_only)
