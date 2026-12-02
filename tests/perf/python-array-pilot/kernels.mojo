"""Time the same three scientific kernels with already-owned input nouns."""
from std.benchmark import keep
from std.time import perf_counter_ns
from std.sys import argv
from mojj import Noun, numpy_add, numpy_diff, numpy_sum
from array_runtime import ArrayView


def measure(rows: Int, cols: Int, repeats: Int, block: Int) raises:
    var data = List[Float64](capacity=rows * cols)
    var shift = List[Float64](capacity=cols)
    for i in range(rows * cols):
        data.append(Float64(i % 29 - 14) / 8.0)
    for i in range(cols):
        shift.append(Float64(i % 7 - 3) / 4.0)
    var matrix = Noun.from_owned_float64(data^)
    matrix.set_shape([rows, cols])
    var offset = Noun.from_owned_float64(shift^)
    comptime Data = Pointer[Float64, MutUntrackedOrigin]
    var matrix_view = ArrayView(
        Data(unsafe_from_address=Int(matrix.float_values.unsafe_ptr())), rows * cols, 2, rows, cols
    )
    var offset_view = ArrayView(
        Data(unsafe_from_address=Int(offset.float_values.unsafe_ptr())), cols, 1, cols, 0
    )
    for warmup in range(2):
        var checksum = Float64(0)
        var start = perf_counter_ns()
        for sample in range(repeats):
            keep(matrix.float_values.unsafe_ptr())
            var result = numpy_sum(numpy_diff(numpy_add(matrix, offset), 1), 1)
            keep(result.float_values.unsafe_ptr())
            checksum += result.float_values[sample % rows]
        var elapsed = perf_counter_ns() - start
        if warmup == 1:
            print("mojo_kernels", rows, cols, repeats, block, elapsed, checksum, sep=",")
        checksum = 0
        start = perf_counter_ns()
        for sample in range(repeats):
            var imported = matrix_view.noun()
            var imported_offset = offset_view.noun()
            keep(imported.float_values.unsafe_ptr())
            keep(imported_offset.float_values.unsafe_ptr())
            checksum += imported.float_values[(sample % rows) * cols] + imported_offset.float_values[0]
        elapsed = perf_counter_ns() - start
        if warmup == 1:
            print("mojo_input_copy", rows, cols, repeats, block, elapsed, checksum, sep=",")


def main() raises:
    print("method,rows,cols,repeats,block,elapsed_ns,checksum")
    var args = argv()
    measure(Int(args[1]), Int(args[2]), Int(args[3]), Int(args[4]))
