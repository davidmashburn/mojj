"""Disposable Linux comparator; reuses packaged matmul trial's dyadic oracle.

The OpenBLAS arm is scratch code, not public Linux provider support. Scoped
library loading, validation, zeroed allocation and result construction are timed.
"""
from std.benchmark import keep
from std.collections import List
from std.ffi import OwnedDLHandle
from std.sys import argv, size_of
from std.testing import assert_equal
from std.time import perf_counter_ns
import mojj as jj
from mojj.nouns import Noun, NounDType, shape_size

comptime _ROW_MAJOR: Int32 = 101
comptime _NO_TRANSPOSE: Int32 = 111
comptime _DGEMM = "cblas_dgemm"
comptime _THREADS = "openblas_get_num_threads"

def matrix(m: Int, n: Int, seed: Int) raises -> jj.Noun:
    var values = List[Float64](length=m * n, fill=0.0)
    for i in range(len(values)):
        values[i] = Float64((i * 17 + seed * 13 + i // 97) % 61 - 30) / 16
    var dims: List[Int] = [m, n]
    return jj.Noun(values).with_shape(dims)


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
def openblas_product(x: Noun, y: Noun, path: String) raises -> Noun:
    if x.rank != 2 or y.rank != 2:
        raise Error("matmul requires rank-two matrices")
    if x.dtype != NounDType.FLOAT64 or y.dtype != NounDType.FLOAT64:
        raise Error("matmul requires Float64 matrices")
    if len(x._dimensions) != 2 or len(y._dimensions) != 2:
        raise Error("matmul matrix shape metadata is invalid")
    if shape_size(x._dimensions) != len(x.float_values) or shape_size(y._dimensions) != len(y.float_values):
        raise Error("matmul matrix shape does not match storage")
    var m = x.axis_length(0)
    var k = x.axis_length(1)
    if k != y.axis_length(0):
        raise Error("matmul inner dimensions must agree")
    var n = y.axis_length(1)
    var dims: List[Int] = [m, n]
    var count = shape_size(dims)
    if count > Int.MAX // size_of[Float64]():
        raise Error("matmul output storage byte count overflows Int")
    var output = List[Float64](length=count, fill=0.0)
    if max(m, max(k, n)) > Int(Int32.MAX):
        raise Error("OpenBLAS requires LP64 dimensions")
    if m and k and n:
        var library = OwnedDLHandle(path)
        var gemm = library.get_function[NoneType](_DGEMM)
        gemm(_ROW_MAJOR, _NO_TRANSPOSE, _NO_TRANSPOSE,
             Int32(m), Int32(n), Int32(k), Float64(1),
             x.float_values.unsafe_ptr(), Int32(k),
             y.float_values.unsafe_ptr(), Int32(n), Float64(0),
             output.unsafe_ptr(), Int32(n))
    var result = Noun(Float64(0))
    result.rank = 2
    result._dimensions = dims^
    result.float_values = output^
    return result^


@no_inline
def product[provider: Bool](a: Noun, b: Noun, path: String) raises -> Noun:
    comptime if provider:
        return openblas_product(a, b, path)
    else:
        return jj.matmul_native(a, b)


def measure[provider: Bool](a: List[Noun], b: List[Noun], expected: List[List[Float64]],
                           reps: Int, variant: Int, path: String) raises -> Tuple[Int, Float64, Float64]:
    var sink: Float64 = 0
    var wanted: Float64 = 0
    var count = len(expected[0])
    var start = perf_counter_ns()
    for rep in range(reps):
        var v = (rep + variant) % 7
        var result = product[provider](a[v], b[v], path)
        var pos = (rep * 23) % count
        sink += result.float_values[pos]
        wanted += expected[v][pos]
        keep(sink)
    var ns = perf_counter_ns() - start
    assert_equal(sink, wanted)
    return Int(ns), sink, wanted


def sample[provider: Bool](a: List[Noun], b: List[Noun], expected: List[List[Float64]],
                          reps: Int, block: Int, path: String) raises:
    var ns, sink, wanted = measure[provider](a, b, expected, reps, block % 7, path)
    print(block, "openblas" if provider else "native", reps, ns, sink, wanted, sep=",")


def main() raises:
    var args = argv()
    var m = Int(args[1])
    var k = Int(args[2])
    var n = Int(args[3])
    var path = String(args[4])
    var has_provider = path != "none"
    var check_only = len(args) > 5 and args[5] == "check"
    if has_provider:
        var library = OwnedDLHandle(path)
        var threads = library.get_function[Int32](_THREADS)
        assert_equal(threads(), Int32(1))
    var a = List[Noun]()
    var b = List[Noun]()
    var expected = List[List[Float64]]()
    for v in range(7):
        a.append(matrix(m, k, v + 1))
        b.append(matrix(k, n, v + 11))
        expected.append(reference(a[v], b[v]))
        verify(m, n, expected[v], product[False](a[v], b[v], path))
        verify(m, n, expected[v], jj.matmul(a[v], b[v]))
        if has_provider:
            verify(m, n, expected[v], product[True](a[v], b[v], path))
    print("block,arm,reps,ns,sink,wanted")
    if check_only:
        return
    var probe = measure[False](a, b, expected, 7, 0, path)[0]
    var reps = max(7, min(140000, (5000000 // max(1, probe)) * 7))
    # Same changing input sequence and reps in each pair. Alternate order.
    for block in range(8):
        if has_provider and block % 2:
            sample[True](a, b, expected, reps, block, path)
        sample[False](a, b, expected, reps, block, path)
        if has_provider and not block % 2:
            sample[True](a, b, expected, reps, block, path)
