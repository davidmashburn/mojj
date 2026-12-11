"""Focused storage/policy checks, binary-exact differential I/O and cost probe."""

from std.benchmark import keep
from std.collections import List
from std.math import inf, nan
from std.memory import bitcast
from std.sys import argv
from std.testing import assert_equal, assert_raises, assert_true
from std.time import perf_counter_ns

from mojj import Expr, Noun
from fft import Direction, MAX_LENGTH, complex_length, pack, scratch_bytes, transform, unpack, workspace_length


def pairs(var values: List[Float64]) raises -> Noun:
    var n = len(values) // 2
    var result = Noun.from_owned_float64(values^)
    result.set_shape([n, 2])
    return result^


def policies() raises:
    var raw = List[Float64]([1., -0.])
    var address = Int(raw.unsafe_ptr())
    var adopted = Noun.from_owned_float64(raw^)
    adopted.set_shape([1, 2])
    assert_equal(Int(adopted.float_values.unsafe_ptr()), address)
    assert_equal(bitcast[DType.uint64](adopted.float_values[1]), UInt64(1) << 63)
    var real = Noun(List[Float64]([1., -2., 3.]))
    var imag = Noun(List[Float64]([4., 5., -6.]))
    var source = pack(real, imag)
    assert_equal(source.dims(), List[Int]([3, 2]))
    assert_true(source.is_float64())
    assert_equal(source.float_values, List[Float64]([1., 4., -2., 5., 3., -6.]))
    real.float_values[0] = 100.
    imag.float_values[0] = 200.
    assert_equal(source.float_values[0], 1.)
    assert_equal(source.float_values[1], 4.)
    var components = unpack(source)
    assert_equal(components[0].float_values, List[Float64]([1., -2., 3.]))
    assert_equal(components[1].float_values, List[Float64]([4., 5., -6.]))
    components[0].float_values[0] = 300.
    components[1].float_values[0] = 400.
    assert_equal(source.float_values[0], 1.)
    assert_equal(source.float_values[1], 4.)
    assert_equal(components[0].dims(), List[Int]([3]))
    assert_equal(components[1].dims(), List[Int]([3]))
    var saved = source.copy()
    var forward = transform(source, Direction.FORWARD)
    assert_equal(source.float_values, saved.float_values)
    assert_equal(source.dims(), saved.dims())
    # A real Mojj phrase can consume the two Float64 columns. Sum_k X[k] = n*x[0].
    var column_sums = Expr["numpy_sum axis 0"].monad(forward)
    assert_equal(column_sums.dims(), List[Int]([2]))
    assert_true(abs(column_sums.float_values[0] - 3.) < 1e-12)
    assert_true(abs(column_sums.float_values[1] - 12.) < 1e-12)
    forward.float_values[0] = 500.
    assert_equal(source.float_values, saved.float_values)
    var singleton = pairs(List[Float64]([-2.5, 3.25]))
    for direction in [Direction.FORWARD, Direction.INVERSE]:
        var out = transform(singleton, direction)
        assert_equal(out.float_values, singleton.float_values)
        assert_equal(out.dims(), List[Int]([1, 2]))
        out.float_values[1] = 600.
        assert_equal(singleton.float_values[1], 3.25)
        var signed_zero = transform(adopted, direction)
        assert_equal(bitcast[DType.uint64](signed_zero.float_values[1]), UInt64(1) << 63)
    var empty = pairs(List[Float64]())
    var empty_parts = unpack(empty)
    assert_equal(complex_length(pack(empty_parts[0], empty_parts[1])), 0)
    for direction in [Direction.FORWARD, Direction.INVERSE]:
        with assert_raises(contains="nonempty"):
            _ = transform(empty, direction)
    with assert_raises(contains="same-shaped"):
        _ = pack(real, Noun(List[Float64]([1.])))
    with assert_raises(contains="same-shaped"):
        _ = pack(real, imag.with_shape([3, 1]))
    with assert_raises(contains="same-shaped"):
        _ = pack(Noun(1.), Noun(2.))
    with assert_raises(contains="Float64"):
        _ = pack(Noun(List[Int]([1, 2, 3])), imag)
    with assert_raises(contains="Float64"):
        _ = transform(Noun(List[Int]([1, 2])), Direction.FORWARD)
    for invalid in [Noun(1.), Noun(List[Float64]([1., 2.])), source.with_shape([2, 3])]:
        with assert_raises(contains="shape [n, 2]"):
            _ = transform(invalid, Direction.FORWARD)
    var malformed = source.copy()
    malformed._dimensions[0] = 4
    with assert_raises(contains="malformed"):
        _ = transform(malformed, Direction.FORWARD)
    malformed = source.copy()
    malformed.int_values.append(1)
    with assert_raises(contains="storage"):
        _ = transform(malformed, Direction.FORWARD)
    malformed = source.copy()
    malformed.rank = 3
    with assert_raises(contains="malformed"):
        _ = transform(malformed, Direction.FORWARD)
    for bad in [inf[DType.float64](), -inf[DType.float64](), nan[DType.float64]()]:
        malformed = source.copy()
        malformed.float_values[1] = bad
        with assert_raises(contains="finite"):
            _ = transform(malformed, Direction.FORWARD)
    with assert_raises(contains="direction"):
        _ = transform(source, Direction(0))
    for invalid_length in [-1, 0]:
        with assert_raises(contains="nonempty"):
            _ = workspace_length(invalid_length)
    assert_equal(workspace_length(1), 0)
    assert_equal(workspace_length(2), 4)
    assert_equal(workspace_length(3), 8)
    assert_equal(workspace_length(17), 64)
    assert_equal(workspace_length(MAX_LENGTH), 2 * MAX_LENGTH)
    assert_equal(scratch_bytes(MAX_LENGTH), 4194304)
    var too_long = pairs(List[Float64](length=2 * (MAX_LENGTH + 1), fill=0.))
    with assert_raises(contains="MAX_LENGTH"):
        _ = transform(too_long, Direction.FORWARD)


def show(result: Noun) raises:
    assert_true(result.is_float64())
    assert_equal(result.dims(), List[Int]([complex_length(result), 2]))
    var words = List[String](capacity=result.length())
    for value in result.float_values:
        words.append(String(bitcast[DType.uint64](value)))
    print(" ".join(words))


def differential() raises:
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    for line in source.splitlines():
        var data = List[Float64]()
        for word in line.split():
            data.append(bitcast[DType.float64](Int64(Int(word))))
        var input = pairs(data^)
        var before = input.float_values.copy()
        var forward = transform(input, Direction.FORWARD)
        show(forward)
        show(transform(input, Direction.INVERSE))
        show(transform(forward, Direction.INVERSE))
        assert_equal(input.float_values, before)


def benchmark() raises:
    # Seven allocation-inclusive batches per operation, after a warm-up.
    for n in [17, 1024, 4093, MAX_LENGTH - 15, MAX_LENGTH]:
        var re = List[Float64](length=n, fill=0.)
        var im = List[Float64](length=n, fill=0.)
        for j in range(n):
            re[j] = Float64((j * 7 + 3) % 31 - 15) / 8
            im[j] = Float64((j * 5 + 2) % 17 - 7) / 4
        var real = Noun.from_owned_float64(re^)
        var imag = Noun.from_owned_float64(im^)
        var input = pack(real, imag)
        var out = transform(input, Direction.FORWARD)
        var parts = unpack(out)
        var reps = max(1, 4096 // n)
        for sample in range(7):
            var start = perf_counter_ns()
            for _ in range(reps):
                out = pack(real, imag)
                keep(out.float_values.unsafe_ptr())
            var pack_ns = (perf_counter_ns() - start) // reps
            start = perf_counter_ns()
            for _ in range(reps):
                parts = unpack(input)
                keep(parts[0].float_values.unsafe_ptr())
                keep(parts[1].float_values.unsafe_ptr())
            var unpack_ns = (perf_counter_ns() - start) // reps
            start = perf_counter_ns()
            for _ in range(reps):
                out = transform(input, Direction.FORWARD)
                keep(out.float_values.unsafe_ptr())
            var forward_ns = (perf_counter_ns() - start) // reps
            start = perf_counter_ns()
            for _ in range(reps):
                out = transform(input, Direction.INVERSE)
                keep(out.float_values.unsafe_ptr())
            var inverse_ns = (perf_counter_ns() - start) // reps
            print(n, sample, reps, workspace_length(n), scratch_bytes(n), pack_ns, unpack_ns, forward_ns, inverse_ns, sep=",")


def main() raises:
    var args = argv()
    if len(args) != 2:
        raise Error("expected check or bench")
    if args[1] == "check":
        policies()
        differential()
    elif args[1] == "bench":
        benchmark()
    else:
        raise Error("expected check or bench")
