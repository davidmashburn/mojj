"""Public direct, NaN-guarded direct and Accelerate at additional sizes."""
from std.benchmark import keep
from std.collections import List
from std.math import isfinite
from std.sys import argv
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns
from mojj import Expr, Noun
from guarded import guarded
from trial import Method, bits, generic, input, public


struct Variant(ImplicitlyCopyable, Equatable):
    var code: Int
    def __init__(out self, code: Int):
        self.code = code
    def __eq__(self, other: Self) -> Bool:
        return self.code == other.code
    comptime DIRECT = Self(0)
    comptime GUARDED = Self(1)
    comptime BLAS = Self(2)
    def name(self) -> String:
        if self == Self.DIRECT:
            return "direct_strict"
        if self == Self.GUARDED:
            return "direct_nan_guard"
        return "accelerate_gemm"


@no_inline
def invoke[method: Int](a: Noun, b: Noun) raises -> Noun:
    comptime if method == Variant.DIRECT.code:
        return public[Method.DIRECT.code](a, b)
    elif method == Variant.GUARDED.code:
        return guarded(a, b)
    else:
        return public[Method.BLAS.code](a, b)


def oracle(a: Noun, b: Noun, m: Int, k: Int, n: Int) raises -> Noun:
    # Independently form each row/column vector and use the existing public
    # vector dot. This avoids cubic generic matrix work at the larger sizes.
    var result = List[Float64](capacity=min(m, n))
    for i in range(min(m, n)):
        var row = List[Float64](capacity=k)
        var column = List[Float64](capacity=k)
        for t in range(k):
            row.append(a.at(i * k + t).as_float())
            column.append(b.at(t * n + i).as_float())
        result.append(Expr["+/ . *"].dyad(Noun.from_owned_float64(row^),
            Noun.from_owned_float64(column^)).as_float())
    return Noun.from_owned_float64(result^)


def verify(m: Int, k: Int, n: Int) raises:
    for fixture in range(2):
        var a = input(m, k, 3, fixture == 0)
        var b = input(k, n, 7, fixture == 0)
        var max_absolute = 0.0
        var max_scaled = 0.0
        for variant in range(7):
            a.float_values[0] = Float64(variant) / (32.0 if fixture == 0 else 3.7)
            var expected = oracle(a, b, m, k, n)
            var direct = invoke[Variant.DIRECT.code](a, b)
            var guard = invoke[Variant.GUARDED.code](a, b)
            var blas = invoke[Variant.BLAS.code](a, b)
            assert_true(expected.is_float64() and guard.is_float64() and blas.is_float64())
            assert_equal(expected.dims(), List[Int]([min(m, n)]))
            assert_equal(guard.dims(), expected.dims())
            assert_equal(blas.dims(), expected.dims())
            for i in range(min(m, n)):
                var reference = expected.float_values[i]
                assert_equal(bits(direct.float_values[i]), bits(reference))
                assert_equal(bits(guard.float_values[i]), bits(reference))
                var error = abs(blas.float_values[i] - reference)
                max_absolute = max(max_absolute, error)
                max_scaled = max(max_scaled, error / (1.0 + abs(reference)))
                assert_true(isfinite(blas.float_values[i]))
                assert_true(error <= 1.0e-11 * (1.0 + abs(reference)))
            if m <= 64 and k <= 64 and n <= 64:
                var full = generic(a, b)
                for i in range(min(m, n)):
                    assert_equal(bits(full.float_values[i]), bits(expected.float_values[i]))
        print("extended_finite_accuracy", m, k, n, fixture, 7,
            max_absolute, max_scaled, sep=",")


@no_inline
def measure[method: Int](mut a: Noun, b: Noun, reps: Int) raises -> Int:
    var sink = 0.0
    var start = perf_counter_ns()
    for rep in range(reps):
        a.float_values[0] = Float64(rep % 7) / 32.0
        keep(a.float_values.unsafe_ptr())
        var result = invoke[method](a, b)
        keep(result.float_values.unsafe_ptr())
        for value in result.float_values:
            sink += value
    var elapsed = Int(perf_counter_ns() - start)
    keep(sink)
    return elapsed


def dispatch(method: Variant, mut a: Noun, b: Noun, reps: Int) raises -> Int:
    if method == Variant.DIRECT:
        return measure[Variant.DIRECT.code](a, b, reps)
    if method == Variant.GUARDED:
        return measure[Variant.GUARDED.code](a, b, reps)
    return measure[Variant.BLAS.code](a, b, reps)


def bench(m: Int, k: Int, n: Int) raises:
    var a = input(m, k, 3)
    var b = input(k, n, 7)
    var counts = List[Int]()
    for code in range(3):
        var method = Variant(code)
        _ = dispatch(method, a, b, 3)
        var probe = dispatch(method, a, b, 7)
        counts.append(max(1, min(100000, 10000000 // max(1, probe))) * 7)
    var orders: List[Int] = [0, 1, 2, 0, 2, 1, 1, 0, 2, 1, 2, 0, 2, 0, 1, 2, 1, 0]
    for sample in range(12):
        for position in range(3):
            var method = Variant(orders[(sample % 6) * 3 + position])
            var count = counts[method.code]
            var elapsed = dispatch(method, a, b, count)
            print("public", m, k, n, sample, position, method.name(), count,
                elapsed, Float64(elapsed) / Float64(count), sep=",")


def main() raises:
    var args = argv()
    var m = Int(args[2])
    var k = Int(args[3])
    var n = Int(args[4])
    if args[1] == "verify":
        verify(m, k, n)
    else:
        bench(m, k, n)
