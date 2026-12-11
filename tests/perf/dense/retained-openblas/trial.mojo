"""Packaged allocating APIs: forced native versus one caller-retained provider."""

from std.benchmark import keep
from std.collections import List
from std.ffi import OwnedDLHandle
from std.memory import bitcast
from std.sys import argv
from std.testing import assert_equal, assert_raises, assert_true
from std.time import perf_counter_ns
import mojj as jj
from mojj.nouns import NounDType
from mojj.openblas import _OpenBLASMatmul
from test_openblas import matrix


comptime VARIANTS = 7
comptime TARGET_NS = 5_000_000
comptime MAX_REPS = 19_999  # A multiple of seven, matching both input streams.


struct Backend(Equatable, ImplicitlyCopyable):
    var tag: Int

    def __init__(out self, tag: Int):
        self.tag = tag

    def __eq__(self, other: Self) -> Bool:
        return self.tag == other.tag

    comptime NATIVE = Self(0)
    comptime RETAINED = Self(1)


def label(backend: Backend) -> String:
    if backend == Backend.NATIVE:
        return "public_native"
    return "retained_openblas"


@no_inline
def product[backend: Backend, origin: Origin[mut=False]](
    mut provider: _OpenBLASMatmul[origin], a: jj.Noun, b: jj.Noun,
) raises -> jj.Noun:
    comptime if backend == Backend.NATIVE:
        return jj.matmul_native(a, b)
    else:
        return provider.matmul(a, b)


def verify(result: jj.Noun, m: Int, k: Int, n: Int, seed: Int) raises:
    assert_equal(result.dims(), List[Int]([m, n]))
    assert_true(result.dtype == NounDType.FLOAT64)
    assert_equal(len(result.float_values), m * n)
    # Same independent integer oracle as tests/test_openblas.mojo. The dyadic
    # input formula and bounded shapes make every result exactly representable.
    for i in range(m):
        for j in range(n):
            var numerator = 0
            for t in range(k):
                var ai = i * k + t
                var bi = t * n + j
                numerator += ((ai * 17 + seed * 13 + ai // 97) % 61 - 30) * (
                    (bi * 17 + (seed + 7) * 13 + bi // 97) % 61 - 30
                )
            assert_equal(result.float_values[i * n + j], Float64(numerator) / 256)


@no_inline
def measure[backend: Backend, origin: Origin[mut=False]](
    mut provider: _OpenBLASMatmul[origin], a: List[jj.Noun], b: List[jj.Noun],
    reps: Int, offset: Int,
) raises -> Tuple[Int, Float64]:
    var sink: Float64 = 0
    var start = perf_counter_ns()
    for rep in range(reps):
        var variant = (rep + offset) % VARIANTS
        var result = product[backend](provider, a[variant], b[variant])
        keep(result.float_values.unsafe_ptr())
        sink += result.float_values[0]
    return Int(perf_counter_ns() - start), sink


def run[origin: Origin[mut=False]](
    backend: Backend, mut provider: _OpenBLASMatmul[origin], a: List[jj.Noun],
    b: List[jj.Noun], reps: Int, offset: Int,
) raises -> Tuple[Int, Float64]:
    if backend == Backend.NATIVE:
        return measure[Backend.NATIVE](provider, a, b, reps, offset)
    return measure[Backend.RETAINED](provider, a, b, reps, offset)


def exceptional[origin: Origin[mut=False]](mut provider: _OpenBLASMatmul[origin]) raises:
    var names: List[String] = ["positive_inf", "negative_inf", "nan", "negative_zero", "subnormal", "overflow", "inf_times_zero"]
    var left: List[Float64] = [Float64("inf"), Float64("-inf"), Float64("nan"), -0.0, 1e-310, 1e308, Float64("inf")]
    var right: List[Float64] = [1, 1, 1, 1, 1, 2, 0]
    for i in range(len(names)):
        var a = jj.Noun(List[Float64]([left[i]])).with_shape([1, 1])
        var b = jj.Noun(List[Float64]([right[i]])).with_shape([1, 1])
        var native = jj.matmul_native(a, b)
        var retained = provider.matmul(a, b)
        print("exception", names[i], bitcast[DType.uint64, 1](native.float_values[0]),
              bitcast[DType.uint64, 1](retained.float_values[0]), sep=",")
    # Non-dyadic products may differ by reduction order or FMA. Check an
    # absolute-sum scaled error budget, rather than requiring matching bits.
    var a = matrix(17, 19, 3)
    var b = matrix(19, 13, 10)
    for i in range(len(a.float_values)):
        a.float_values[i] /= 1.7
    for i in range(len(b.float_values)):
        b.float_values[i] /= 2.3
    var actual = provider.matmul(a, b)
    var native = jj.matmul_native(a, b)
    var max_error: Float64 = 0
    for i in range(17):
        for j in range(13):
            var total: Float64 = 0
            var magnitude: Float64 = 0
            for t in range(19):
                var term = a.float_values[i * 19 + t] * b.float_values[t * 13 + j]
                total += term
                magnitude += abs(term)
            assert_true(abs(actual.float_values[i * 13 + j] - total) <= 5e-15 * magnitude)
            assert_true(abs(native.float_values[i * 13 + j] - total) <= 5e-15 * magnitude)
            max_error = max(max_error, abs(actual.float_values[i * 13 + j] - total))
    print("decimal", max_error, sep=",")


def main() raises:
    var args = argv()
    if len(args) != 6:
        raise Error("usage: trial LIBRARY M K N PAIRS")
    var m = Int(args[2])
    var k = Int(args[3])
    var n = Int(args[4])
    var pairs = Int(args[5])
    if min(m, min(k, n)) < 1 or max(m, max(k, n)) > 128 or pairs < 2 or pairs > 24:
        raise Error("bounded trial requires dimensions 1..128 and pairs 2..24")
    # One owner and one provider for the entire process, with serial calls.
    # Opening, ABI negotiation and symbol resolution are not in call timers.
    var start = perf_counter_ns()
    var library = OwnedDLHandle(args[1])
    var opened = perf_counter_ns()
    var provider = jj.load_openblas_matmul(library)
    var resolved = perf_counter_ns()
    var threads = library.get_function[Int32]("openblas_get_num_threads")
    var parallel = library.get_function[Int32]("openblas_get_parallel")
    assert_equal(threads(), Int32(1))
    print("provider", provider.configuration(), threads(), parallel(), sep=",")
    print("init", Int(opened - start), Int(resolved - opened), sep=",")
    var a = List[jj.Noun]()
    var b = List[jj.Noun]()
    for variant in range(VARIANTS):
        a.append(matrix(m, k, variant + 1))
        b.append(matrix(k, n, variant + 8))
    start = perf_counter_ns()
    var first = provider.matmul(a[0], b[0])
    var first_ns = Int(perf_counter_ns() - start)
    keep(first.float_values.unsafe_ptr())
    verify(first, m, k, n, 1)
    print("first_call", first_ns, sep=",")
    for variant in range(VARIANTS):
        verify(jj.matmul_native(a[variant], b[variant]), m, k, n, variant + 1)
        verify(provider.matmul(a[variant], b[variant]), m, k, n, variant + 1)
    exceptional(provider)
    # Missing providers raise: no optional-provider wrapper/fallback is timed.
    with assert_raises():
        _ = OwnedDLHandle("/nonexistent/mojj-retained-openblas-library")
    # Full-stream correctness is established above. This per-batch checksum
    # (also checked in Python) makes the changing timed outputs observable.
    for backend in [Backend.NATIVE, Backend.RETAINED]:
        _ = run(backend, provider, a, b, VARIANTS, 0)
    var native_probe = run(Backend.NATIVE, provider, a, b, VARIANTS, 0)[0]
    var provider_probe = run(Backend.RETAINED, provider, a, b, VARIANTS, 0)[0]
    var cycles = max(1, min(MAX_REPS // VARIANTS, TARGET_NS // max(1, min(native_probe, provider_probe))))
    var reps = cycles * VARIANTS
    print("calibration", native_probe, provider_probe, reps, sep=",")
    for sample in range(pairs):
        # AB/BA balanced; both halves see exactly the same stream and count.
        for position in range(2):
            var backend = Backend((sample + position) % 2)
            var elapsed, sink = run(backend, provider, a, b, reps, sample % VARIANTS)
            print("sample", sample, position, label(backend), reps, elapsed, sink, sep=",")
    # Mutation and another call cannot change any input, earlier output, or
    # retained output. Check every input element after all measured calls.
    for variant in range(VARIANTS):
        assert_equal(a[variant].float_values, matrix(m, k, variant + 1).float_values)
        assert_equal(b[variant].float_values, matrix(k, n, variant + 8).float_values)
        verify(provider.matmul(a[variant], b[variant]), m, k, n, variant + 1)
    var again = provider.matmul(a[0], b[0])
    again.float_values[0] += 100
    a[0].float_values[0] += 200
    b[0].float_values[0] += 300
    verify(first, m, k, n, 1)
    assert_equal(threads(), Int32(1))
    print("checks", "oracle_ownership_threads_passed", sep=",")
