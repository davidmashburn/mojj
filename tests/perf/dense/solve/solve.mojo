"""Experiment only: Float64 column-major solve with partial row pivoting.

The caller supplies two binary Float64 arrays and their shape. Both backends
receive copies of the same arrays in preallocated workspace on every call.
"""

from std.benchmark import keep
from std.collections import List
from std.ffi import external_call
from std.memory import bitcast
from std.sys import argv
from std.time import perf_counter_ns


struct Backend(Equatable, ImplicitlyCopyable):
    var code: Int

    def __init__(out self, code: Int):
        self.code = code

    def __eq__(self, other: Self) -> Bool:
        return self.code == other.code

    comptime NATIVE = Self(0)
    comptime ACCELERATE = Self(1)
    comptime NATIVE_NAME = "native"
    comptime ACCELERATE_NAME = "accelerate"


@no_inline
def native_solve(mut a: List[Float64], mut b: List[Float64], n: Int, nrhs: Int) -> Int:
    # Gaussian elimination stores L below the diagonal and U on/above it.
    # Division uses the pivot directly: a reciprocal could overflow when a
    # perfectly valid pivot is subnormal.
    for k in range(n):
        var pivot = k
        var largest = abs(a[k + k * n])
        for row in range(k + 1, n):
            var candidate = abs(a[row + k * n])
            if candidate > largest:
                largest = candidate
                pivot = row
        if largest == 0.0:
            return k + 1
        if pivot != k:
            for col in range(n):
                var hold = a[k + col * n]
                a[k + col * n] = a[pivot + col * n]
                a[pivot + col * n] = hold
            for rhs in range(nrhs):
                var hold = b[k + rhs * n]
                b[k + rhs * n] = b[pivot + rhs * n]
                b[pivot + rhs * n] = hold
        var diagonal = a[k + k * n]
        for row in range(k + 1, n):
            a[row + k * n] = a[row + k * n] / diagonal
        # Contiguous row updates in column-major storage; no explicit SIMD,
        # blocking, reciprocal multiplication, or BLAS calls in this prototype.
        for col in range(k + 1, n):
            var pivot_value = a[k + col * n]
            for row in range(k + 1, n):
                a[row + col * n] -= a[row + k * n] * pivot_value
        for rhs in range(nrhs):
            var pivot_value = b[k + rhs * n]
            for row in range(k + 1, n):
                b[row + rhs * n] -= a[row + k * n] * pivot_value
    for rhs in range(nrhs):
        for reverse_row in range(n):
            var row = n - 1 - reverse_row
            var value = b[row + rhs * n]
            for col in range(row + 1, n):
                value -= a[row + col * n] * b[col + rhs * n]
            b[row + rhs * n] = value / a[row + row * n]
    return 0


def solve(mut a: List[Float64], mut b: List[Float64], mut pivots: List[Int32], n: Int, nrhs: Int, backend: Backend) -> Int:
    if backend == Backend.NATIVE:
        return native_solve(a, b, n, nrhs)
    return Int(external_call["mojj_dgesv", Int32](
        Int32(n), Int32(nrhs), a.unsafe_ptr(), b.unsafe_ptr(), pivots.unsafe_ptr()
    ))


def main() raises:
    var args = argv()
    if len(args) != 8:
        raise Error("Expected native|accelerate n nrhs A.bin B.bin reps samples")
    var backend = Backend.NATIVE
    if args[1] == Backend.ACCELERATE_NAME:
        backend = Backend.ACCELERATE
    elif args[1] != Backend.NATIVE_NAME:
        raise Error("Unknown backend")
    var n = Int(args[2])
    var nrhs = Int(args[3])
    var reps = Int(args[6])
    var samples = Int(args[7])
    if n <= 0 or nrhs <= 0 or reps < 0 or samples <= 0:
        raise Error("Invalid dimensions or repetition counts")
    var original_a = List[Float64](length=n * n, fill=0.0)
    var original_b = List[Float64](length=n * nrhs, fill=0.0)
    var a_path = args[4]
    var b_path = args[5]
    if external_call["mojj_read_f64", Int32](a_path.unsafe_ptr(), original_a.unsafe_ptr(), n * n) != 0:
        raise Error("Could not read A fixture")
    if external_call["mojj_read_f64", Int32](b_path.unsafe_ptr(), original_b.unsafe_ptr(), n * nrhs) != 0:
        raise Error("Could not read B fixture")
    var a = original_a.copy()
    var b = original_b.copy()
    var pivots = List[Int32](length=n, fill=0)
    var info = solve(a, b, pivots, n, nrhs, backend)
    print("info", info, sep=",")
    for index in range(len(b)):
        print("x_bits", index, bitcast[DType.uint64, 1](b[index]), sep=",")
    if info != 0 or reps == 0:
        return
    # Every measured call starts from the same A and B. Copying is part of the
    # user-facing destructive-solver cost and is included for both backends.
    for _ in range(4):
        for index in range(len(a)):
            a[index] = original_a[index]
        for index in range(len(b)):
            b[index] = original_b[index]
        keep(solve(a, b, pivots, n, nrhs, backend))
    var sink = 0.0
    for sample in range(samples):
        var start = perf_counter_ns()
        for repetition in range(reps):
            for index in range(len(a)):
                a[index] = original_a[index]
            for index in range(len(b)):
                b[index] = original_b[index]
            var actual_info = solve(a, b, pivots, n, nrhs, backend)
            keep(actual_info)
            keep(b.unsafe_ptr())
            sink += b[repetition % len(b)]
        var elapsed = perf_counter_ns() - start
        print("sample", sample, reps, elapsed, sink, sep=",")
    keep(sink)
