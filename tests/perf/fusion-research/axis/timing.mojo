from std.benchmark import keep
from std.collections import List
from std.time import perf_counter_ns
from std.testing import assert_equal
from mojj import Noun
from mojj.numpy_arrays import numpy_add, numpy_diff, numpy_sum
from probe import fused, sample


def measure[virtual: Bool](mut x: Noun, b: Noun, rows: Int, cols: Int, d: Int, a: Int, block: Int, reps: Int) raises -> Float64:
    var checksum = Float64(0)
    var start = perf_counter_ns()
    for rep in range(reps):
        x.float_values[0] = Float64(rep % 17)
        var result: Noun
        comptime if virtual:
            result = fused(x, b, rows, cols, d, a)
        else:
            result = numpy_sum(numpy_diff(numpy_add(x, b), d), a)
        checksum += result.float_values[0]
        keep(result.float_values.unsafe_ptr())
    var elapsed = perf_counter_ns() - start
    print(rows, cols, d, a, block, virtual, reps, elapsed, checksum, sep=",")
    return checksum


def main() raises:
    print("rows,cols,diff_axis,sum_axis,block,virtual,reps,total_ns,checksum")
    for rows in List[Int]([8, 128, 512]):
        var cols = 128
        var data = List[Float64]()
        for i in range(rows * cols):
            data.append(sample(i, False))
        var x = Noun.from_owned_float64(data^)
        x.set_shape(List[Int]([rows, cols]))
        var b = Noun(List[Float64](length=cols, fill=0.25))
        var reps = max(12, 400000 // (rows * cols))
        for d in range(2):
            for a in range(2):
                for block in range(7):
                    var eager: Float64
                    var virtual: Float64
                    if block % 2 == 0:
                        eager = measure[False](x, b, rows, cols, d, a, block, reps)
                        virtual = measure[True](x, b, rows, cols, d, a, block, reps)
                    else:
                        virtual = measure[True](x, b, rows, cols, d, a, block, reps)
                        eager = measure[False](x, b, rows, cols, d, a, block, reps)
                    assert_equal(eager, virtual)
