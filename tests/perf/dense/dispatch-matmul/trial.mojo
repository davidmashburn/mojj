"""Allocating Noun API timings; compile against a precompiled mojj package."""

from std.benchmark import keep
from std.collections import List
from std.sys import argv
from std.time import perf_counter_ns
import mojj as jj
from mojj._accelerate import DenseBackend, accelerate_available
from mojj.matmul import _matmul_with_backend
from mojj.nouns import NounDType


def label(backend: DenseBackend) -> String:
    if backend == DenseBackend.AUTO:
        return "public_auto"
    if backend == DenseBackend.NATIVE:
        return "public_native"
    return "forced_accelerate"


def matrix(m: Int, n: Int, seed: Int) raises -> jj.Noun:
    var values = List[Float64](length=m * n, fill=0.0)
    for i in range(len(values)):
        values[i] = Float64((i * 17 + seed * 13 + i // 97) % 61 - 30) / 16
    var dims: List[Int] = [m, n]
    return jj.Noun(values).with_shape(dims)


@no_inline
def product[backend: DenseBackend](a: jj.Noun, b: jj.Noun) raises -> jj.Noun:
    comptime if backend == DenseBackend.AUTO:
        return jj.matmul(a, b)
    elif backend == DenseBackend.NATIVE:
        return jj.matmul_native(a, b)
    else:
        return _matmul_with_backend(a, b, DenseBackend.ACCELERATE)


def reference(a: jj.Noun, b: jj.Noun) raises -> List[Float64]:
    var m = a.axis_length(0)
    var k = a.axis_length(1)
    var n = b.axis_length(1)
    var expected = List[Float64](length=m * n, fill=0.0)
    var ap = a.float_values.unsafe_ptr()
    var bp = b.float_values.unsafe_ptr()
    for i in range(m):
        for j in range(n):
            var total: Float64 = 0
            for t in range(k):
                total += ap[unsafe_offset=i * k + t] * bp[unsafe_offset=t * n + j]
            expected[i * n + j] = total
    return expected^


def verify(m: Int, n: Int, expected: List[Float64], result: jj.Noun) raises:
    var dims: List[Int] = [m, n]
    if result.dims() != dims or result.dtype != NounDType.FLOAT64:
        raise Error("matrix product metadata mismatch")
    if result.float_values != expected:
        raise Error("matrix product mismatch")


@no_inline
def measure[backend: DenseBackend](a: List[jj.Noun], b: List[jj.Noun], reps: Int, variant: Int) raises -> Int:
    var start = perf_counter_ns()
    for rep in range(reps):
        var result = product[backend](a[(rep + variant) % 7], b[(rep + variant) % 7])
        keep(result.float_values.unsafe_ptr())
    return Int(perf_counter_ns() - start)


def dispatch(backend: DenseBackend, a: List[jj.Noun], b: List[jj.Noun], reps: Int, variant: Int = 0) raises -> Int:
    if backend == DenseBackend.AUTO:
        return measure[DenseBackend.AUTO](a, b, reps, variant)
    elif backend == DenseBackend.NATIVE:
        return measure[DenseBackend.NATIVE](a, b, reps, variant)
    return measure[DenseBackend.ACCELERATE](a, b, reps, variant)


def main() raises:
    if not accelerate_available():
        raise Error("benchmark requires Accelerate DGEMM; no fallback timings")
    var args = argv()
    var m = Int(args[1])
    var k = Int(args[2])
    var n = Int(args[3])
    var a = List[jj.Noun]()
    var b = List[jj.Noun]()
    for variant in range(7):
        a.append(matrix(m, k, variant + 1))
        b.append(matrix(k, n, variant + 11))
        var expected = reference(a[variant], b[variant])
        verify(m, n, expected, product[DenseBackend.AUTO](a[variant], b[variant]))
        verify(m, n, expected, product[DenseBackend.NATIVE](a[variant], b[variant]))
        verify(m, n, expected, product[DenseBackend.ACCELERATE](a[variant], b[variant]))
    var reps = List[Int]()
    for code in range(3):
        var backend = DenseBackend(code)
        _ = dispatch(backend, a, b, 7)
        var probe = dispatch(backend, a, b, 7)
        var cycles = min(20000, 5000000 // max(1, probe))
        reps.append(max(1, cycles * 7))
    var orders: List[Int] = [0, 1, 2, 0, 2, 1, 1, 0, 2, 1, 2, 0, 2, 0, 1, 2, 1, 0]
    for sample in range(12):
        for position in range(3):
            var backend = DenseBackend(orders[(sample % 6) * 3 + position])
            var count = reps[backend.tag]
            var elapsed = dispatch(backend, a, b, count, sample % 7)
            print(m, k, n, sample, position, label(backend), count, elapsed,
                  Float64(elapsed) / Float64(count), sep=",")
