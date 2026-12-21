"""Matched timings for the opt-in mean-of-square reducer. See docs/INCREMENTAL.md."""
from std.benchmark import keep
from std.math import sqrt
from std.testing import assert_equal
from std.time import perf_counter_ns
from std.ffi import external_call
from std.sys import size_of
from std.sys.info import CompilationTarget
from mojj.core import Map, Mean, Square
from mojj.incremental import SquareMean
from mojj.strings import Expr


comptime SAMPLES = 41
comptime Batch = Expr["mean of square"]


def now() -> Int:
    # perf_counter_ns has microsecond granularity on this Darwin toolchain.
    comptime if CompilationTarget.is_macos():
        comptime CLOCK_MONOTONIC_RAW = 4
        return Int(external_call["clock_gettime_nsec_np", UInt64](Int32(CLOCK_MONOTONIC_RAW)))
    else:
        return Int(perf_counter_ns())


struct Timings:
    var samples: List[Int]

    def __init__(out self):
        self.samples = List[Int](capacity=SAMPLES)

    def record(mut self, start: Int):
        self.add(now() - start)

    def add(mut self, elapsed: Int):
        var pos = len(self.samples)
        while pos and self.samples[pos - 1] > elapsed:
            pos -= 1
        self.samples.insert(pos, elapsed)

    def report(self, method: String):
        print(method, self.samples[SAMPLES // 2], self.samples[95 * SAMPLES // 100])


@no_inline
def kernel(values: List[Float64]) raises -> Float64:
    return Mean[Map[Square]].evaluate(values)


@no_inline
def batch(values: List[Float64]) raises -> Float64:
    return Batch.reduce(values)


def trace(n: Int, k: Int, scattered: Bool, expensive: Bool = False) raises:
    var values = List[Float64](length=n, fill=1.0)
    var source = values.copy()
    var indices = List[Int](capacity=k)
    var base = SquareMean()
    var diff = SquareMean()
    var known = SquareMean()
    var raw = Timings()
    var full = Timings()
    var rebuild = Timings()
    var comparison = Timings()
    var delta = Timings()
    var setup = Timings()
    var r = 1221
    _ = base.update(0, values)
    _ = diff.update(0, values)
    _ = known.update(0, values)
    var allocations = 0
    var retained = 0
    for revision in range(1, SAMPLES + 1):
        # Stratified random positions are ordered, unique and reproducible.
        indices.clear()
        r = (r * 48271) % 2147483647
        var first = r % (n - k + 1)
        for j in range(k):
            r = (r * 48271) % 2147483647
            var i = j * (n // k) + r % (n // k) if scattered else first + j
            indices.append(i)
            var x = Float64(1 + (revision + i) % 127)
            source[i] = x * x
            if not expensive:
                values[i] = x
        keep(values.unsafe_ptr())
        keep(source.unsafe_ptr())

        # For the expensive variant the input consists of perfect squares.
        # Both paths produce exactly the same integral transformed vector.
        var old_pointer = Int(known._previous.unsafe_ptr())
        var start = now()
        if expensive:
            for i in indices:
                values[i] = sqrt(source[i])
        var fast = known.update_changed(revision - 1, revision, values, indices)
        keep(fast)
        delta.record(start)
        if old_pointer != Int(known._previous.unsafe_ptr()):
            allocations += 1
        retained = max(retained, known._previous.capacity() * size_of[Float64]() + size_of[SquareMean]())

        start = now()
        if expensive:
            for i in range(n):
                values[i] = sqrt(source[i])
        var expected = batch(values)
        keep(expected)
        full.record(start)
        assert_equal(fast, expected)

        start = now()
        var scalar = kernel(values)
        keep(scalar)
        raw.record(start)
        assert_equal(scalar, expected)

        start = now()
        var scanned = diff.update(revision, values)
        keep(scanned)
        comparison.record(start)
        assert_equal(scanned, expected)

        start = now()
        var reset = base.update(2 * revision, values)
        keep(reset)
        rebuild.record(start)
        assert_equal(reset, expected)

        start = now()
        var cold = SquareMean()
        var initial = cold.update(revision, values)
        keep(initial)
        keep(cold._previous.unsafe_ptr())
        setup.record(start)
        assert_equal(initial, expected)

    assert_equal(base.rebuilds, SAMPLES + 1)
    assert_equal(known.rebuilds, 1)
    assert_equal(diff.rebuilds, 1)
    print("n k scattered sqrt", n, k, scattered, expensive)
    print("retained_bytes delta_buffer_changes", retained, allocations)
    raw.report("kernel")
    full.report("batch")
    comparison.report("diff")
    delta.report("delta")
    rebuild.report("rebuild")
    setup.report("setup")


def main() raises:
    print("method median_ns p95_ns")
    trace(5, 1, True)
    trace(5, 5, False)
    for n in List[Int]([4096, 1048576]):
        trace(n, 1, True)
        trace(n, 64, False)
        trace(n, 64, True)
        trace(n, n, False)
        trace(n, 64, True, True)
