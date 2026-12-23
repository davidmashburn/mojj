"""Compare end-to-end snapshot publication with and without a write log."""
from std.benchmark import keep
from std.testing import assert_equal
from blocks import Bounds, BlockRange, scan
from incremental_extrema import now, SAMPLES


comptime RESCAN = 0
comptime COMPARE = 1
comptime TOUCHED = 2


struct Producer[width: Int]:
    var values: List[Int]
    var random: Int
    var revision: Int
    var state: BlockRange[Self.width]

    def __init__(out self, n: Int, seed: Int):
        self.values = List[Int](length=n, fill=0)
        self.random = seed
        self.revision = 0
        self.state = BlockRange[Self.width]()

    @no_inline
    def publish[method: Int](mut self, edits: Int, span: Int) raises -> Bounds:
        # Keep the previous vector alive until the next publication completes.
        var values = self.values.copy()
        keep(values.unsafe_ptr())
        var log = List[Int](capacity=edits if method == TOUCHED else 0)
        self.random = self.random * 48271 % 2147483647
        var first = self.random % (len(values) - span + 1)
        for _ in range(edits):
            self.random = self.random * 48271 % 2147483647
            var i = first + self.random % span
            # Later writes to the same position supersede earlier writes.
            values[i] = self.random - 1073741824
            comptime if method == TOUCHED:
                log.append(i)
        var base = self.revision
        self.revision += 1
        var answer: Bounds
        comptime if method == RESCAN:
            answer = scan(values, 0, len(values))
        elif method == COMPARE:
            answer = self.state.update_between(base, self.revision, self.values, values).bounds
        else:
            comptime assert method == TOUCHED
            answer = self.state.update_touched(base, self.revision, values, log).bounds
        self.values = values^
        return answer

    def measure[method: Int](mut self, edits: Int, span: Int, mut answers: List[Bounds]) raises -> Int:
        var start = now()
        for j in range(len(answers)):
            answers[j] = self.publish[method](edits, span)
            keep(answers[j].low)
            keep(answers[j].high)
        return now() - start


def measure[width: Int](trial: Int, n: Int, edits: Int, span: Int) raises:
    var seed = 13 + trial * 101
    var batch = Producer[width](n, seed)
    var compared = Producer[width](n, seed)
    var touched = Producer[width](n, seed)
    _ = compared.state.update(0, compared.values)
    _ = touched.state.update(0, touched.values)
    var repeats = 512 if n == 5 else (16 if n == 4096 else 1)
    var a = List[Bounds](length=repeats, fill=Bounds())
    var b = a.copy()
    var c = a.copy()
    var rows = List[Tuple[Int, Int, Int, Int]](capacity=SAMPLES)
    for sample in range(SAMPLES):
        var elapsed = List[Int](length=3, fill=0)
        for slot in range(3):
            var method = (sample + trial + slot) % 3
            if method == RESCAN:
                elapsed[method] = batch.measure[RESCAN](edits, span, a)
            elif method == COMPARE:
                elapsed[method] = compared.measure[COMPARE](edits, span, b)
            else:
                elapsed[method] = touched.measure[TOUCHED](edits, span, c)
        for i in range(repeats):
            assert_equal(a[i].low, b[i].low)
            assert_equal(a[i].low, c[i].low)
            assert_equal(a[i].high, b[i].high)
            assert_equal(a[i].high, c[i].high)
        var start = now()
        var cold = BlockRange[width]()
        var answer = cold.update(touched.revision, touched.values)
        keep(cold._blocks.unsafe_ptr())
        var setup = now() - start
        assert_equal(answer.bounds.low, a[repeats - 1].low)
        assert_equal(answer.bounds.high, a[repeats - 1].high)
        rows.append((elapsed[RESCAN], elapsed[COMPARE], elapsed[TOUCHED], setup))
    assert_equal(batch.values, compared.values)
    assert_equal(batch.values, touched.values)
    assert_equal(compared.state.result.revision, repeats * SAMPLES)
    assert_equal(touched.state.result.revision, repeats * SAMPLES)
    assert_equal(compared.state.rebuilds, 1)
    assert_equal(touched.state.rebuilds, 1)
    for sample in range(SAMPLES):
        var row = rows[sample]
        print(trial, width, n, edits, span, sample, repeats, row[0], row[1], row[2], row[3], sep=",")


def sweep[width: Int](trial: Int, n: Int) raises:
    measure[width](trial, n, 1, n)
    for divisor in List[Int]([1024, 64, 4]):
        var edits = n // divisor
        measure[width](trial, n, edits, n)
        measure[width](trial, n, edits, edits // 2)


def main() raises:
    print("trial,width,n,edits,span,sample,repeats,scan_ns,compare_ns,touched_ns,setup_ns")
    for trial in range(2):
        measure[64](trial, 5, 1, 5)
        measure[64](trial, 5, 4, 5)
        sweep[64](trial, 4096)
        sweep[1024](trial, 1048576)
