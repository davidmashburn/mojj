"""Compare a two-extremum scan with a block index, including producer writes."""
from std.benchmark import keep
from std.testing import assert_equal
from blocks import Bounds, BlockRange, scan
from incremental_extrema import now, SAMPLES


@no_inline
def timed[indexed: Bool, width: Int](
    mut values: List[Int], mut state: BlockRange[width], indices: List[Int],
    revision: Int, mut answers: List[Bounds],
) raises -> Int:
    var start = now()
    for step in range(len(answers)):
        for i in indices:
            values[i] = ~values[i]
        keep(values.unsafe_ptr())
        comptime if indexed:
            var base = revision + step
            answers[step] = state.update_changed(base, base + 1, values, indices).bounds
        else:
            answers[step] = scan(values, 0, len(values))
        keep(answers[step].low)
        keep(answers[step].high)
    return now() - start


def measure[width: Int](trial: Int, n: Int, k: Int, scattered: Bool) raises:
    var repeats = 512 if n == 5 else (16 if n == 4096 else 1)
    var values = List[Int](capacity=n)
    for i in range(n):
        values.append((i * 48271) % 131073 - 65536)
    var indexed = values.copy()
    var state = BlockRange[width]()
    _ = state.update(0, indexed)
    var a = List[Bounds](length=repeats, fill=Bounds())
    var b = a.copy()
    var positions = List[Int](length=k, fill=0)
    var rows = List[Tuple[Int, Int, Int]](capacity=SAMPLES)
    for sample in range(SAMPLES):
        var stride = n // k if scattered else 1
        var first = ((sample + 1) * 48271) % (stride if scattered else n - k + 1)
        for j in range(k):
            positions[j] = first + j * stride
        var revision = sample * repeats
        var scan_ns: Int
        var index_ns: Int
        if (sample + trial) % 2 == 0:
            scan_ns = timed[False, width](values, state, positions, revision, a)
            index_ns = timed[True, width](indexed, state, positions, revision, b)
        else:
            index_ns = timed[True, width](indexed, state, positions, revision, b)
            scan_ns = timed[False, width](values, state, positions, revision, a)
        for i in range(repeats):
            assert_equal(a[i].low, b[i].low)
            assert_equal(a[i].high, b[i].high)

        var start = now()
        var cold = BlockRange[width]()
        var answer = cold.update(revision + repeats, indexed)
        keep(cold._blocks.unsafe_ptr())
        var setup_ns = now() - start
        assert_equal(answer.bounds.low, a[repeats - 1].low)
        assert_equal(answer.bounds.high, a[repeats - 1].high)
        rows.append((scan_ns, index_ns, setup_ns))
    assert_equal(state.rebuilds, 1)
    assert_equal(state.result.revision, SAMPLES * repeats)
    assert_equal(values, indexed)
    for sample in range(SAMPLES):
        var row = rows[sample]
        print(
            trial, width, n, k, Int(scattered), sample, repeats, state.retained_bytes(),
            row[0], row[1], row[2], sep=",",
        )


def sweep[width: Int](trial: Int) raises:
    for n in List[Int]([5, 4096, 1048576]):
        measure[width](trial, n, 1, False)
        if n != 5:
            for k in List[Int]([64, n // 16, n // 4]):
                measure[width](trial, n, k, False)
                measure[width](trial, n, k, True)
        measure[width](trial, n, n, False)


def main() raises:
    print("trial,width,n,k,scattered,sample,repeats,retained_bytes,scan_ns,index_ns,setup_ns")
    sweep[64](0)
    sweep[256](0)
    sweep[1024](0)
    sweep[1024](1)
    sweep[256](1)
    sweep[64](1)
