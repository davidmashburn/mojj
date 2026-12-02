"""Time one stable value or index sort shape, axis and data distribution."""

from std.sys import argv
from std.time import perf_counter_ns
from mojj import Noun
from mojj.numpy_sort import numpy_argsort, numpy_sort


def main() raises:
    var a = argv()
    var rows = Int(a[1])
    var cols = Int(a[2])
    var axis = Int(a[3])
    var mode = Int(a[4])
    var indices = Int(a[5]) != 0
    var reps = Int(a[6])
    var seed = Int(a[7])
    var n = rows * cols
    var data = Noun(List[Float64]())
    if mode == 3:
        data = Noun(List[Bool]())
    var state = UInt64(seed)
    for i in range(n):
        state = state * UInt64(6364136223846793005) + 1
        var value = (Int(state >> 48) - 32768)
        if mode == 0:
            data.float_values.append(Float64(value))
        elif mode == 1:
            data.float_values.append(Float64(i))
        elif mode == 2:
            data.float_values.append(Float64(value % 8))
        else:
            data.bool_values.append(value > 0)
    data.set_shape([rows, cols])
    var warm = numpy_argsort(data, axis) if indices else numpy_sort(data, axis)
    var sink = Float64(warm.length())
    var start = perf_counter_ns()
    for r in range(reps):
        var result = numpy_argsort(data, axis) if indices else numpy_sort(data, axis)
        var i = (r * 13 + seed) % n
        if indices:
            sink += Float64(result.int_values[i])
        elif mode == 3:
            sink += Float64(Int(result.bool_values[i]))
        else:
            sink += result.float_values[i]
    print(perf_counter_ns() - start, sink)
