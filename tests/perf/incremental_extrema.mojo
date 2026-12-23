"""Standalone minimum and maximum trial. See docs/EXTREMA.md."""

from std.benchmark import keep
from std.ffi import external_call
from std.sys import argv, size_of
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
def rescan[minimum: Bool](values: List[Int]) -> Int:
    comptime if minimum:
        var best = Int(-EMPTY)
        for x in values:
            best = min(best, x)
        return best
    else:
        var best = Int(EMPTY)
        for x in values:
            best = max(best, x)
        return best


struct Frequencies[minimum: Bool]:
    """The bounded domain is symmetric, so min(x) = -max(-x)."""
    comptime sign = -1 if Self.minimum else 1
    var counts: List[Int]
    var highest: Int

    def __init__(out self, values: List[Int]):
        self.counts = List[Int](length=BINS, fill=0)
        self.highest = EMPTY
        for x in values:
            self.add(x)

    def add(mut self, x: Int):
        var key = Self.sign * x
        self.counts[key + LIMIT] += 1
        self.highest = max(self.highest, key)

    def remove(mut self, x: Int):
        self.counts[Self.sign * x + LIMIT] -= 1

    def replace(mut self, old: Int, new: Int):
        self.remove(old)
        self.add(new)

    def extremum(mut self) -> Int:
        while self.highest > EMPTY and self.counts[self.highest + LIMIT] == 0:
            self.highest -= 1
        return Self.sign * self.highest


def check_removals[minimum: Bool]() raises:
    comptime sign = -1 if minimum else 1
    var values: List[Int] = [-5 * sign, 7 * sign, 7 * sign, -3 * sign]
    var index = Frequencies[minimum](values)
    assert_equal(index.extremum(), 7 * sign)
    for expected in List[Int]([7, -3, -5, EMPTY]):
        var i = 1 if len(values) > 1 else 0
        index.remove(values.pop(i))
        assert_equal(index.extremum(), expected * sign)
        assert_equal(index.extremum(), rescan[minimum](values))
    index.add(LIMIT)
    index.add(-LIMIT)
    assert_equal(index.extremum(), sign * LIMIT)
    index.replace(sign * LIMIT, -sign * LIMIT)
    assert_equal(index.extremum(), -sign * LIMIT)
    index.replace(-sign * LIMIT, sign * LIMIT)
    assert_equal(index.extremum(), sign * LIMIT)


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


def replay[indexed: Bool, minimum: Bool](
    mut values: List[Int], mut index: Frequencies[minimum], k: Int, wide: Bool,
    first_revision: Int, mut answers: List[Int],
):
    for step in range(len(answers)):
        var revision = first_revision + step
        if k == 1:
            # Introduce two equal extrema and remove them one at a time.
            var i = revision % 2
            var low = -LIMIT if wide else i + 1
            var high = LIMIT if wide else 7
            var x = high if revision % 4 < 2 else low
            comptime if minimum:
                x = -x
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
            answers[step] = index.extremum()
        else:
            answers[step] = rescan[minimum](values)
        keep(answers[step])


@no_inline
def measure[indexed: Bool, minimum: Bool](
    mut values: List[Int], mut index: Frequencies[minimum], k: Int, wide: Bool,
    first_revision: Int, mut answers: List[Int],
) -> Int:
    var start = now()
    replay[indexed, minimum](values, index, k, wide, first_revision, answers)
    return now() - start


def check_replay[minimum: Bool]() raises:
    comptime sign = -1 if minimum else 1
    var values: List[Int] = [sign, 2 * sign, 3 * sign, 4 * sign, 5 * sign]
    var indexed = values.copy()
    var index = Frequencies[minimum](values)
    var scan = List[Int](length=8, fill=0)
    var answers = scan.copy()
    for k in List[Int]([1, 2, 5]):
        replay[False, minimum](values, index, k, False, 0, scan)
        replay[True, minimum](indexed, index, k, False, 0, answers)
        assert_equal(answers, scan)
        assert_equal(indexed, values)


def trial[minimum: Bool](n: Int, k: Int, repeats: Int, wide: Bool = False) raises:
    var a = List[Int](length=n, fill=-LIMIT)
    if not wide:
        for i in range(n):
            a[i] = 1 + i % 5
    comptime if minimum:
        for i in range(n):
            a[i] = -a[i]
    var b = a.copy()
    var index = Frequencies[minimum](b)
    var left = List[Int](length=repeats, fill=0)
    var right = left.copy()
    var scan = Samples()
    var update = Samples()
    var setup = Samples()
    var savings = Samples()
    var wins = 0
    for sample in range(SAMPLES):
        var first = sample * repeats
        var elapsed_scan: Int
        var elapsed_update: Int
        if sample % 2:
            elapsed_scan = measure[False, minimum](a, index, k, wide, first, left)
            elapsed_update = measure[True, minimum](b, index, k, wide, first, right)
        else:
            elapsed_update = measure[True, minimum](b, index, k, wide, first, right)
            elapsed_scan = measure[False, minimum](a, index, k, wide, first, left)
        assert_equal(left, right)
        scan.add(elapsed_scan)
        update.add(elapsed_update)
        savings.add(elapsed_scan - elapsed_update)
        if elapsed_scan > elapsed_update:
            wins += 1
        var start = now()
        var fresh = Frequencies[minimum](a)
        keep(fresh.counts.unsafe_ptr())
        var answer = fresh.extremum()
        setup.add(now() - start)
        assert_equal(answer, left[repeats - 1])
    assert_equal(a, b)
    var retained = size_of[Frequencies[minimum]]() + index.counts.capacity() * size_of[Int]()
    print("n k wide repeats bytes wins", n, k, wide, repeats, retained, wins)
    scan.report("scan", repeats)
    update.report("index", repeats)
    setup.report("setup", 1)
    var gain = savings.median()
    if gain > 0:
        print("break_even_revisions", (setup.median() * repeats + gain - 1) // gain)
    else:
        print("no_break_even")


def benchmark[minimum: Bool]() raises:
    print("method median_ns p95_ns")
    trial[minimum](5, 1, 512)
    trial[minimum](5, 5, 512)
    trial[minimum](5, 1, 8, True)
    comptime large = 1048576
    trial[minimum](large, 1, 4)
    trial[minimum](large, 64, 4)
    trial[minimum](large, large // 4, 4)
    trial[minimum](large, large, 4)
    trial[minimum](large, 1, 4, True)


def main() raises:
    check_removals[False]()
    check_removals[True]()
    var args = argv()
    if len(args) == 1:
        benchmark[False]()
    elif len(args) == 2 and args[1] == "--minimum":
        benchmark[True]()
    elif len(args) == 2 and args[1] == "--check":
        check_replay[False]()
        check_replay[True]()
        print("minimum and maximum checks passed")
    else:
        raise Error("usage: incremental_extrema [--check | --minimum]")
