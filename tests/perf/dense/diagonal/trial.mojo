"""Diagonal of A dot B: Mojj, strict direct loop, Accelerate GEMM+extract."""
from std.benchmark import keep
from std.collections import List
from std.ffi import external_call
from std.math import isfinite
from std.memory import bitcast
from std.sys import argv
from std.testing import assert_equal, assert_raises, assert_true
from std.time import perf_counter_ns
from mojj import Expr, Noun


struct Method(ImplicitlyCopyable, Equatable):
    var code: Int
    def __init__(out self, code: Int):
        self.code = code
    def __eq__(self, other: Self) -> Bool:
        return self.code == other.code
    comptime GENERIC = Self(0)
    comptime DIRECT = Self(1)
    comptime BLAS = Self(2)
    def name(self) -> String:
        if self == Self.GENERIC:
            return "mojj_generic"
        if self == Self.DIRECT:
            return "direct_strict"
        return "accelerate_gemm"


struct Scope(ImplicitlyCopyable, Equatable):
    var code: Int
    def __init__(out self, code: Int):
        self.code = code
    def __eq__(self, other: Self) -> Bool:
        return self.code == other.code
    comptime PUBLIC = Self(0)
    comptime PREPARED = Self(1)
    def name(self) -> String:
        return "public" if self == Self.PUBLIC else "prepared"


def extract(product: Noun) raises -> Noun:
    var m = product.axis_length(0)
    var n = product.axis_length(1)
    var count = min(m, n)
    if product.is_int():
        var values = List[Int](capacity=count)
        for i in range(count):
            values.append(product.at(i * n + i).as_int())
        return Noun(values)
    var values = List[Float64](capacity=count)
    for i in range(count):
        values.append(product.at(i * n + i).as_float())
    return Noun.from_owned_float64(values^)


@no_inline
def generic(a: Noun, b: Noun) raises -> Noun:
    return extract(Expr["+/ . *"].dyad(a, b))


def eligible(a: Noun, b: Noun) raises -> Bool:
    if a.rank != 2 or b.rank != 2 or not a.is_float64() or not b.is_float64():
        return False
    var m = a.axis_length(0)
    var k = a.axis_length(1)
    var n = b.axis_length(1)
    return (k > 0 and k == b.axis_length(0)
            and len(a.float_values) == m * k and len(b.float_values) == k * n
            and m > 0 and n > 0 and max(m, max(k, n)) <= 2147483647)


@no_inline
def direct_prepared(a: List[Float64], b: List[Float64], mut out: List[Float64],
                    m: Int, k: Int, n: Int):
    # Insert is a right fold with no identity addition for a nonempty axis.
    for i in range(min(m, n)):
        var acc = a[i * k + k - 1] * b[(k - 1) * n + i]
        for t in reversed(range(k - 1)):
            var product = a[i * k + t] * b[t * n + i]
            acc = product + acc
        out[i] = acc


@no_inline
def blas_prepared(a: List[Float64], b: List[Float64], mut c: List[Float64],
                  mut out: List[Float64], m: Int, k: Int, n: Int):
    _ = external_call["mojj_diagonal_gemm", Int32](
        Int32(m), Int32(k), Int32(n), a.unsafe_ptr(), b.unsafe_ptr(),
        c.unsafe_ptr(), out.unsafe_ptr())


@no_inline
def public[method: Int](a: Noun, b: Noun) raises -> Noun:
    if method == Method.GENERIC.code or not eligible(a, b):
        return generic(a, b)
    var m = a.axis_length(0)
    var k = a.axis_length(1)
    var n = b.axis_length(1)
    var output = List[Float64](length=min(m, n), fill=0.0)
    comptime if method == Method.DIRECT.code:
        direct_prepared(a.float_values, b.float_values, output, m, k, n)
    else:
        var c = List[Float64](length=m * n, fill=0.0)
        blas_prepared(a.float_values, b.float_values, c, output, m, k, n)
    return Noun.from_owned_float64(output^)


def input(rows: Int, cols: Int, salt: Int, exact: Bool = True) raises -> Noun:
    var data = List[Float64](capacity=rows * cols)
    for i in range(rows * cols):
        var v = Float64((i * 17 + salt) % 101 - 50)
        data.append(v / (32.0 if exact else 31.7))
    var noun = Noun.from_owned_float64(data^)
    noun.set_shape([rows, cols])
    return noun^


def bits(value: Float64) -> UInt64:
    return bitcast[DType.uint64, 1](value)


def verify_case(m: Int, k: Int, n: Int) raises:
    var a = input(m, k, 3, False)
    var b = input(k, n, 7, False)
    var max_absolute = 0.0
    var max_scaled = 0.0
    for variant in range(7):
        a.float_values[0] = Float64(variant) / 3.7
        var reference = generic(a, b)
        var direct = public[Method.DIRECT.code](a, b)
        var blas = public[Method.BLAS.code](a, b)
        assert_equal(reference.dims(), List[Int]([min(m, n)]))
        assert_true(reference.is_float64() and direct.is_float64() and blas.is_float64())
        assert_equal(reference.dims(), direct.dims())
        assert_equal(reference.dims(), blas.dims())
        for i in range(min(m, n)):
            var expected = reference.float_values[i]
            assert_equal(bits(direct.float_values[i]), bits(expected))
            var error = abs(blas.float_values[i] - expected)
            max_absolute = max(max_absolute, error)
            max_scaled = max(max_scaled, error / (1.0 + abs(expected)))
            assert_true(isfinite(blas.float_values[i]))
            assert_true(error <= 1.0e-11 * (1.0 + abs(expected)))
    print("finite_accuracy", m, k, n, 7, max_absolute, max_scaled, sep=",")


def verify() raises:
    for size in List[Int]([4, 16, 64]):
        verify_case(size, size, size)
    verify_case(128, 32, 64)
    verify_case(32, 128, 64)

    var a = Noun(List[Float64]([1.0e16, -1.0e16, 1.])).with_shape([1, 3])
    var b = Noun(List[Float64]([1., 1., 1.])).with_shape([3, 1])
    var reference = generic(a, b)
    var candidate = public[Method.DIRECT.code](a, b)
    var blas = public[Method.BLAS.code](a, b)
    assert_equal(reference.float_values[0], 0.0)
    assert_equal(bits(candidate.float_values[0]), bits(reference.float_values[0]))
    print("cancellation", reference.float_values[0], candidate.float_values[0], blas.float_values[0], sep=",")

    var patterns: List[UInt64] = [0x8000000000000000, 0x7FF0000000000000,
            0x7FF8000000000042, 0x7FF0000000000044, 0x0000000000000001]
    for pattern in patterns:
        var x = Noun(List[Float64]([bitcast[DType.float64, 1](pattern)])).with_shape([1, 1])
        var y = Noun(List[Float64]([1.])).with_shape([1, 1])
        var expected = generic(x, y)
        var actual = public[Method.DIRECT.code](x, y)
        var approximate = public[Method.BLAS.code](x, y)
        assert_equal(bits(actual.float_values[0]), bits(expected.float_values[0]))
        print("exceptional_bits", pattern, bits(expected.float_values[0]), bits(actual.float_values[0]), bits(approximate.float_values[0]), sep=",")

    # Both desired diagonal values fit in Int; an off-diagonal product overflows.
    var xi = Noun(List[Int]([Int.MAX, 1])).with_shape([2, 1])
    var yi = Noun(List[Int]([1, 2])).with_shape([1, 2])
    with assert_raises(contains="overflow"):
        _ = generic(xi, yi)
    with assert_raises(contains="overflow"):
        _ = public[Method.DIRECT.code](xi, yi)
    with assert_raises(contains="overflow"):
        _ = public[Method.BLAS.code](xi, yi)
    print("offdiagonal_int_overflow,generic_and_guarded_candidates_raise")

    var x = input(2, 2, 3)
    var short = input(2, 3, 7)
    _ = short.float_values.pop()  # Missing an off-diagonal cell only.
    with assert_raises(contains="noun index out of range"):
        _ = generic(x, short)
    with assert_raises(contains="noun index out of range"):
        _ = public[Method.DIRECT.code](x, short)
    with assert_raises(contains="noun index out of range"):
        _ = public[Method.BLAS.code](x, short)
    print("shortened_storage,generic_and_guarded_candidates_raise")

    var bad = input(3, 2, 4)
    with assert_raises(contains="contracted axes"):
        _ = public[Method.DIRECT.code](x, bad)
    with assert_raises(contains="contracted axes"):
        _ = public[Method.BLAS.code](x, bad)
    var empty_left = input(2, 0, 3)
    var empty_right = input(0, 3, 7)
    var empty_expected = generic(empty_left, empty_right)
    assert_equal(empty_expected.as_floats(), public[Method.DIRECT.code](empty_left, empty_right).as_floats())
    assert_equal(empty_expected.as_floats(), public[Method.BLAS.code](empty_left, empty_right).as_floats())
    print("empty_inner_and_shape_errors,passed")
    print("verification,passed")


@no_inline
def measure[method: Int, scope: Int](mut a: Noun, b: Noun, mut c: List[Float64],
              mut output: List[Float64], m: Int, k: Int, n: Int, reps: Int) raises -> Int:
    var sink = 0.0
    var start = perf_counter_ns()
    for rep in range(reps):
        a.float_values[0] = Float64(rep % 7) / 32.0
        keep(a.float_values.unsafe_ptr())
        comptime if scope == Scope.PUBLIC.code or method == Method.GENERIC.code:
            var result = public[method](a, b)
            keep(result.float_values.unsafe_ptr())
            for value in result.float_values:
                sink += value
        elif method == Method.DIRECT.code:
            direct_prepared(a.float_values, b.float_values, output, m, k, n)
            keep(output.unsafe_ptr())
            for value in output:
                sink += value
        else:
            blas_prepared(a.float_values, b.float_values, c, output, m, k, n)
            keep(output.unsafe_ptr())
            for value in output:
                sink += value
    var elapsed = Int(perf_counter_ns() - start)
    keep(sink)
    return elapsed


def dispatch(method: Method, scope: Scope, mut a: Noun, b: Noun, mut c: List[Float64],
              mut output: List[Float64], m: Int, k: Int, n: Int, reps: Int) raises -> Int:
    if method == Method.GENERIC:
        return measure[Method.GENERIC.code, Scope.PUBLIC.code](a, b, c, output, m, k, n, reps)
    if method == Method.DIRECT:
        if scope == Scope.PUBLIC:
            return measure[Method.DIRECT.code, Scope.PUBLIC.code](a, b, c, output, m, k, n, reps)
        return measure[Method.DIRECT.code, Scope.PREPARED.code](a, b, c, output, m, k, n, reps)
    if scope == Scope.PUBLIC:
        return measure[Method.BLAS.code, Scope.PUBLIC.code](a, b, c, output, m, k, n, reps)
    return measure[Method.BLAS.code, Scope.PREPARED.code](a, b, c, output, m, k, n, reps)


def bench(m: Int, k: Int, n: Int, scope: Scope) raises:
    var a = input(m, k, 3)
    var b = input(k, n, 7)
    var c = List[Float64](length=m * n, fill=0.0)
    var output = List[Float64](length=min(m, n), fill=0.0)
    var reps = List[Int]()
    for code in range(3):
        var method = Method(code)
        _ = dispatch(method, scope, a, b, c, output, m, k, n, 3)
        var probe = dispatch(method, scope, a, b, c, output, m, k, n, 7)
        # Target roughly 10 ms; use whole seven-variant cycles for every method.
        var cycles = max(1, min(100000, 10000000 // max(1, probe)))
        reps.append(cycles * 7)
    # All six method orders, repeated twice. One CSV row per paired block/method.
    var orders: List[Int] = [0, 1, 2, 0, 2, 1, 1, 0, 2, 1, 2, 0, 2, 0, 1, 2, 1, 0]
    for sample in range(12):
        for position in range(3):
            var method = Method(orders[(sample % 6) * 3 + position])
            var count = reps[method.code]
            var elapsed = dispatch(method, scope, a, b, c, output, m, k, n, count)
            print(scope.name(), m, k, n, sample, position, method.name(), count, elapsed,
                  Float64(elapsed) / Float64(count), sep=",")


def memory(method: Method, m: Int, k: Int, n: Int) raises:
    var before = external_call["mojj_diagonal_maxrss", UInt64]()
    var a = input(m, k, 3)
    var b = input(k, n, 7)
    var after_inputs = external_call["mojj_diagonal_maxrss", UInt64]()
    var c = List[Float64]()
    var output = List[Float64]()
    _ = dispatch(method, Scope.PUBLIC, a, b, c, output, m, k, n, 1)
    var peak = external_call["mojj_diagonal_maxrss", UInt64]()
    print(method.name(), m, k, n, before, after_inputs, peak, sep=",")


def main() raises:
    var args = argv()
    if len(args) == 1 or args[1] == "verify":
        verify()
        return
    if args[1] == "memory":
        memory(Method(Int(args[2])), Int(args[3]), Int(args[4]), Int(args[5]))
        return
    if args[1] == "bench":
        bench(Int(args[2]), Int(args[3]), Int(args[4]), Scope(Int(args[5])))
        return
    raise Error("expected verify, memory METHOD M K N, or bench M K N SCOPE")
