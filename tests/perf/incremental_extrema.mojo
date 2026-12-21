"""Standalone maximum-maintenance trial. See docs/EXTREMA.md."""

from std.benchmark import keep
from std.ffi import external_call
from std.sys import size_of
from std.sys.info import CompilationTarget
from std.testing import assert_equal
from std.time import perf_counter_ns


comptime LIMIT = 65536
comptime BINS = 2 * LIMIT + 1
comptime EMPTY = -LIMIT - 1
comptime SAMPLES = 41


def now() -> Int:
    comptime if CompilationTarget.is_macos():
        comptime CLOCK_MONOTONIC_RAW = 4
        return Int(external_call["clock_gettime_nsec_np", UInt64](Int32(CLOCK_MONOTONIC_RAW)))
    else:
        return Int(perf_counter_ns())


@no_inline
def rescan(values: List[Int]) -> Int:
    var best = Int(EMPTY)
    for x in values:
        best = max(best, x)
    return best


struct Frequencies:
    """Trusted bounded values. Defer descending until all edits are applied."""
    var counts: List[Int]
    var highest: Int

    def __init__(out self, values: List[Int]):
        self.counts = List[Int](length=BINS, fill=0)
        self.highest = EMPTY
        for x in values:
            self.counts[x + LIMIT] += 1
            self.highest = max(self.highest, x)

    def replace(mut self, old: Int, new: Int):
        self.counts[old + LIMIT] -= 1
        self.counts[new + LIMIT] += 1
        self.highest = max(self.highest, new)

    def maximum(mut self) -> Int:
        while self.highest > EMPTY and self.counts[self.highest + LIMIT] == 0:
            self.highest -= 1
        return self.highest


def check_removals() raises:
    var values: List[Int] = [-5, 7, 7, -3]
    var index = Frequencies(values)
    assert_equal(index.maximum(), 7)
    for expected in List[Int]([7, -3, -5, EMPTY]):
        var i = 1 if len(values) > 1 else 0
        var removed = values.pop(i)
        index.counts[removed + LIMIT] -= 1
        assert_equal(index.maximum(), expected)
        assert_equal(index.maximum(), rescan(values))
    var limits: List[Int] = [-LIMIT, LIMIT]
    var edge = Frequencies(limits)
    edge.replace(LIMIT, -LIMIT)
    assert_equal(edge.maximum(), -LIMIT)
    edge.replace(-LIMIT, LIMIT)
    assert_equal(edge.maximum(), LIMIT)


struct Samples:
    var times: List[Int]

    def __init__(out self):
        self.times = List[Int](capacity=SAMPLES)

    def add(mut self, duration: Int):
        var i = len(self.times)
        while i and self.times[i - 1] > duration:
            i -= 1
        self.times.insert(i, duration)

    def median(self) -> Int:
        return self.times[SAMPLES // 2]

    def report(self, method: String, repeats: Int):
        print(method, self.median() // repeats, self.times[95 * SAMPLES // 100] // repeats)


@no_inline
def measure[indexed: Bool](
    mut values: List[Int], mut index: Frequencies, k: Int, wide: Bool,
    first_revision: Int, mut answers: List[Int],
) -> Int:
    var start = now()
    for step in range(len(answers)):
        var revision = first_revision + step
        if k == 1:
            # Raise two maxima, lower one, then remove the last occurrence.
            var i = revision % 2
            var low = -LIMIT if wide else i + 1
            var high = LIMIT if wide else 7
            var x = high if revision % 4 < 2 else low
            comptime if indexed:
                index.replace(values[i], x)
            values[i] = x
        else:
            # Contiguous sign flips change every targeted value.
            var first = (revision * 48271) % (len(values) - k + 1)
            for i in range(first, first + k):
                var x = -values[i]
                comptime if indexed:
                    index.replace(values[i], x)
                values[i] = x
        keep(values.unsafe_ptr())
        comptime if indexed:
            answers[step] = index.maximum()
        else:
            answers[step] = rescan(values)
        keep(answers[step])
    return now() - start


def trial(n: Int, k: Int, repeats: Int, wide: Bool = False) raises:
    var a = List[Int](length=n, fill=-LIMIT)
    if not wide:
        for i in range(n):
            a[i] = 1 + i % 5
    var b = a.copy()
    var index = Frequencies(b)
    var left = List[Int](length=repeats, fill=0)
    var right = left.copy()
    var scan = Samples()
    var update = Samples()
    var setup = Samples()
    var savings = Samples()
    var wins = 0
    for sample in range(SAMPLES):
        var first = sample * repeats
        var elapsed_scan = 0
        var elapsed_update = 0
        if sample % 2:
            elapsed_scan = measure[False](a, index, k, wide, first, left)
            elapsed_update = measure[True](b, index, k, wide, first, right)
        else:
            elapsed_update = measure[True](b, index, k, wide, first, right)
            elapsed_scan = measure[False](a, index, k, wide, first, left)
        assert_equal(left, right)
        scan.add(elapsed_scan)
        update.add(elapsed_update)
        savings.add(elapsed_scan - elapsed_update)
        if elapsed_scan > elapsed_update:
            wins += 1
        var start = now()
        var fresh = Frequencies(a)
        keep(fresh.counts.unsafe_ptr())
        var answer = fresh.maximum()
        setup.add(now() - start)
        assert_equal(answer, left[repeats - 1])
    assert_equal(a, b)
    var retained = size_of[Frequencies]() + index.counts.capacity() * size_of[Int]()
    print("n k wide repeats bytes wins", n, k, wide, repeats, retained, wins)
    scan.report("scan", repeats)
    update.report("index", repeats)
    setup.report("setup", 1)
    var gain = savings.median()
    if gain > 0:
        print("break_even_revisions", (setup.median() * repeats + gain - 1) // gain)
    else:
        print("no_break_even")


def main() raises:
    check_removals()
    print("method median_ns p95_ns")
    trial(5, 1, 512)
    trial(5, 5, 512)
    trial(5, 1, 8, True)
    comptime large = 1048576
    trial(large, 1, 4)
    trial(large, 64, 4)
    trial(large, large // 4, 4)
    trial(large, large, 4)
    trial(large, 1, 4, True)
