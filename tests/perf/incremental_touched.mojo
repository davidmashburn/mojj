"""Time a synchronous producer from unordered writes through publication."""
from std.benchmark import keep
from std.testing import assert_equal
from incremental import Batch, SAMPLES, now
from mojj.incremental import SquareMean


comptime BATCH = 0
comptime NORMALIZE = 1
comptime TOUCHED = 2


def normalize(mut indices: List[Int]):
    sort(indices)
    var count = 0
    for j in range(len(indices)):
        var i = indices[j]
        if count == 0 or indices[count - 1] != i:
            indices[count] = i
            count += 1
    indices.resize(count, 0)


struct Producer:
    var values: List[Float64]
    var random: Int
    var revision: Int
    var state: SquareMean

    def __init__(out self, n: Int, seed: Int):
        self.values = List[Float64](length=n, fill=1.)
        self.random = seed
        self.revision = 0
        self.state = SquareMean()

    @no_inline
    def publish[method: Int](mut self, edits: Int, span: Int) raises -> Float64:
        var touches = List[Int](capacity=0 if method == BATCH else edits)
        # A moving window of span positions. Every draw is with replacement.
        self.random = self.random * 48271 % 2147483647
        var first = self.random % (len(self.values) - span + 1)
        for j in range(edits):
            self.random = self.random * 48271 % 2147483647
            var i = first + self.random % span
            self.values[i] += 1.
            comptime if method != BATCH:
                touches.append(i)
        self.revision += 1
        comptime if method == BATCH:
            return Batch.reduce(self.values)
        elif method == NORMALIZE:
            normalize(touches)
            return self.state.update_changed(self.revision - 1, self.revision, self.values, touches)
        else:
            comptime assert method == TOUCHED
            return self.state.update_touched(self.revision - 1, self.revision, self.values, touches)

    def measure[method: Int](mut self, edits: Int, span: Int, mut answers: List[Float64]) raises -> Int:
        var start = now()
        for i in range(len(answers)):
            answers[i] = self.publish[method](edits, span)
            keep(answers[i])
        return now() - start


def compare(trial: Int, n: Int, edits: Int, span: Int) raises:
    var repeats = 128 if n == 5 else (8 if n == 4096 else 1)
    var seed = 2309 + trial * 701
    var batch = Producer(n, seed)
    var ordered = Producer(n, seed)
    var touched = Producer(n, seed)
    _ = ordered.state.update(0, ordered.values)
    _ = touched.state.update(0, touched.values)
    var a = List[Float64](length=repeats, fill=0.)
    var b = a.copy()
    var c = a.copy()
    var blocks = List[Tuple[Int, Int, Int, Int]](capacity=SAMPLES)
    for sample in range(SAMPLES):
        var scan = 0
        var normalized = 0
        var direct = 0
        for j in range(3):
            var method = (sample + (j if trial == 0 else 2 - j)) % 3
            if method == BATCH:
                scan = batch.measure[BATCH](edits, span, a)
            elif method == NORMALIZE:
                normalized = ordered.measure[NORMALIZE](edits, span, b)
            else:
                direct = touched.measure[TOUCHED](edits, span, c)
        assert_equal(a, b)
        assert_equal(a, c)
        var start = now()
        var cold = SquareMean()
        var value = cold.update(touched.revision, touched.values)
        keep(cold._previous.unsafe_ptr())
        var setup = now() - start
        assert_equal(value, a[repeats - 1])
        blocks.append((scan, normalized, direct, setup))
    assert_equal(batch.values, ordered.values)
    assert_equal(batch.values, touched.values)
    assert_equal(ordered.state.rebuilds, 1)
    assert_equal(touched.state.rebuilds, 1)
    assert_equal(ordered.state.revision, repeats * SAMPLES)
    assert_equal(touched.state.revision, repeats * SAMPLES)
    for sample in range(SAMPLES):
        var row = blocks[sample]
        print(trial, n, edits, span, sample, repeats, row[0], row[1], row[2], row[3], sep=",")


def main() raises:
    print("trial,n,edits,span,sample,repeats,batch_ns,normalized_ns,touched_ns,setup_ns")
    for trial in range(2):
        compare(trial, 5, 1, 5)
        compare(trial, 5, 4, 5)
        for n in List[Int]([4096, 1048576]):
            compare(trial, n, 1, n)
            for d in List[Int]([1024, 64, 4]):
                var edits = n // d
                compare(trial, n, edits, n)
                compare(trial, n, edits, edits // 2)
