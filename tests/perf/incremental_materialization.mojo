"""Time from applying a visible edit through returning the reduction.

Each method owns an independent producer. The producer retains its source
and normally sends a fresh vector each revision. The synchronous trial can
lend its private source until the reduction returns. Only delta collects indices.
"""
from std.benchmark import keep
from std.sys import size_of
from std.testing import assert_equal
from incremental import Batch, SAMPLES, Timings, now
from mojj.incremental import SquareMean


comptime BORROWED = 0
comptime OWNED = 1
comptime DELTA = 2


struct Producer:
    var source: List[Float64]
    var state: SquareMean
    var revision: Int
    var random: Int

    def __init__(out self, n: Int):
        self.source = List[Float64](length=n, fill=1.0)
        self.state = SquareMean()
        self.revision = 0
        self.random = 1221

    @no_inline
    def publish[method: Int, synchronous: Bool = False](mut self, k: Int, scattered: Bool) raises -> Float64:
        var n = len(self.source)
        var positions = List[Int](capacity=k if method == DELTA else 0)
        self.random = self.random * 48271 % 2147483647
        var first = self.random % (n - k + 1)
        for j in range(k):
            var i = first + j
            if scattered:
                # Exactly one edit per disjoint stratum, in index order.
                self.random = self.random * 48271 % 2147483647
                i = j * (n // k) + self.random % (n // k)
            self.source[i] += 1.0
            comptime if method == DELTA:
                positions.append(i)
        self.revision += 1
        comptime if synchronous:
            comptime if method == DELTA:
                return self.state.update_changed(
                    self.revision - 1, self.revision, self.source, positions
                )
            else:
                comptime assert method == BORROWED
                return Batch.reduce(self.source)
        var vector = self.source.copy()
        keep(vector.unsafe_ptr())
        comptime if method == DELTA:
            return self.state.update_changed(
                self.revision - 1, self.revision, vector, positions
            )
        elif method == OWNED:
            return Batch.reduce_owned(vector^)
        else:
            return Batch.reduce(vector)

    def measure[method: Int, synchronous: Bool = False](
        mut self, k: Int, scattered: Bool, mut results: List[Float64]
    ) raises -> Int:
        var start = now()
        for i in range(len(results)):
            results[i] = self.publish[method, synchronous](k, scattered)
            keep(results[i])
        return now() - start


def report_savings(label: String, savings: Timings, setup: Timings, repeats: Int):
    var gain = savings.samples[SAMPLES // 2]
    var wins = 0
    for sample in savings.samples:
        if sample > 0:
            wins += 1
    # Charge the entire cold reducer, even though batch also pays to seed.
    var cost = setup.samples[SAMPLES // 2] * repeats
    if gain > 0:
        print(label, "wins", wins, "break_even_edits", (cost + gain - 1) // gain)
    else:
        print(label, "wins", wins, "no_break_even")


def compare(n: Int, k: Int, scattered: Bool, repeats: Int) raises:
    var borrowed = Producer(n)
    var owned = Producer(n)
    var delta = Producer(n)
    _ = delta.state.update(0, delta.source)
    var a = List[Float64](length=repeats, fill=0.0)
    var b = a.copy()
    var c = a.copy()
    var batch_times = Timings()
    var owned_times = Timings()
    var delta_times = Timings()
    var setup = Timings()
    var vs_batch = Timings()
    var vs_owned = Timings()
    for sample in range(SAMPLES):
        var t_batch = 0
        var t_owned = 0
        var t_delta = 0
        # Rotate first, middle and last across matched blocks.
        for position in range(3):
            var method = (sample + position) % 3
            if method == BORROWED:
                t_batch = borrowed.measure[BORROWED](k, scattered, a)
            elif method == OWNED:
                t_owned = owned.measure[OWNED](k, scattered, b)
            else:
                t_delta = delta.measure[DELTA](k, scattered, c)
        assert_equal(a, b)
        assert_equal(a, c)
        batch_times.add(t_batch)
        owned_times.add(t_owned)
        delta_times.add(t_delta)
        vs_batch.add(t_batch - t_delta)
        vs_owned.add(t_owned - t_delta)
        var start = now()
        var cold = SquareMean()
        var value = cold.update(delta.revision, delta.source)
        keep(cold._previous.unsafe_ptr())
        setup.record(start)
        assert_equal(value, c[repeats - 1])

    assert_equal(delta.state.rebuilds, 1)
    assert_equal(delta.state.revision, repeats * SAMPLES)
    assert_equal(borrowed.source, delta.source)
    assert_equal(owned.source, delta.source)
    var retained = size_of[SquareMean]() + delta.state._previous.capacity() * size_of[Float64]()
    print("n k scattered edits_per_block retained_bytes", n, k, scattered, repeats, retained)
    batch_times.report("borrowed")
    owned_times.report("owned")
    delta_times.report("delta")
    setup.report("single_setup")
    report_savings("vs_borrowed", vs_batch, setup, repeats)
    report_savings("vs_owned", vs_owned, setup, repeats)


def main() raises:
    print("method median_ns_per_block p95_ns_per_block")
    compare(5, 1, True, 512)
    compare(5, 5, False, 512)
    for n in List[Int]([4096, 1048576]):
        var repeats = 16 if n == 4096 else 1
        compare(n, 1, True, repeats)
        compare(n, 64, False, repeats)
        compare(n, 64, True, repeats)
        compare(n, n // 4, True, repeats)
        compare(n, n, False, repeats)
