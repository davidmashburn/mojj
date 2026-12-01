"""Whole packaged solve calls, including validation, copies, and provider load."""

from std.benchmark import keep
from std.collections import List
from std.sys import argv
from std.time import perf_counter_ns

from mojj._accelerate import DenseBackend, accelerate_solve_available
from mojj.nouns import Noun
from mojj.solve import _solve_with_backend, solve


def _call(a: Noun, b: Noun, backend: DenseBackend) raises -> Noun:
    if backend == DenseBackend.AUTO:
        return solve(a, b)
    return _solve_with_backend(a, b, backend)


def main() raises:
    var args = argv()
    if len(args) != 6:
        raise Error("Expected native|accelerate|auto n nrhs reps samples")
    var backend = DenseBackend.AUTO
    if args[1] == "native":
        backend = DenseBackend.NATIVE
    elif args[1] == "accelerate":
        backend = DenseBackend.ACCELERATE
    elif args[1] != "auto":
        raise Error("Unknown backend")
    var n = Int(args[2])
    var nrhs = Int(args[3])
    var reps = Int(args[4])
    var samples = Int(args[5])
    if n < 1 or nrhs < 1 or reps < 1 or samples < 1:
        raise Error("Invalid dimensions or repetition counts")
    var av = List[Float64](length=n * n, fill=0.)
    var bv = List[Float64](length=n * nrhs, fill=0.)
    var known = List[Float64](length=n * nrhs, fill=0.)
    for row in range(n):
        for rhs in range(nrhs):
            known[row * nrhs + rhs] = Float64((row * 3 + rhs * 7) % 23 - 11) / 8.
        for column in range(n):
            av[row * n + column] = Float64((row * 7 + column * 3) % 11 - 5) / 16.
            if row == column:
                av[row * n + column] += Float64(n + 2)
    for row in range(n):
        for rhs in range(nrhs):
            for column in range(n):
                bv[row * nrhs + rhs] += av[row * n + column] * known[column * nrhs + rhs]
    var a = Noun.from_owned_float64(av^)
    a.set_shape([n, n])
    var b = Noun.from_owned_float64(bv^)
    if nrhs > 1:
        b.set_shape([n, nrhs])
    var check = _call(a, b, backend)
    var largest_error: Float64 = 0.
    var largest_residual: Float64 = 0.
    var a_norm: Float64 = 0.
    var x_norm: Float64 = 0.
    var b_norm: Float64 = 0.
    for row in range(n):
        var a_row_norm: Float64 = 0.
        for column in range(n):
            a_row_norm += abs(a.float_values[row * n + column])
        a_norm = max(a_norm, a_row_norm)
        for rhs in range(nrhs):
            var index = row * nrhs + rhs
            largest_error = max(largest_error, abs(check.float_values[index] - known[index]))
            x_norm = max(x_norm, abs(check.float_values[index]))
            b_norm = max(b_norm, abs(b.float_values[index]))
            var reconstructed: Float64 = 0.
            for column in range(n):
                reconstructed += a.float_values[row * n + column] * check.float_values[column * nrhs + rhs]
            largest_residual = max(largest_residual, abs(reconstructed - b.float_values[index]))
    var scaled_residual = largest_residual / (a_norm * x_norm + b_norm)
    if largest_error > 2.0e-12 or scaled_residual > 5.0e-14:
        raise Error("Accuracy preflight failed")
    print("check", largest_error, scaled_residual, accelerate_solve_available(), sep=",")
    for _ in range(4):
        var warmup = _call(a, b, backend)
        keep(warmup.float_values.unsafe_ptr())
    var sink: Float64 = 0.
    for sample in range(samples):
        var start = perf_counter_ns()
        for repetition in range(reps):
            var result = _call(a, b, backend)
            sink += result.float_values[repetition % len(result.float_values)]
            keep(result.float_values.unsafe_ptr())
        var elapsed = perf_counter_ns() - start
        print("sample", sample, reps, elapsed, sink, sep=",")
    keep(sink)
