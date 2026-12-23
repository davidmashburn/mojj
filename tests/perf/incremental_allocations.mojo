"""Count aligned allocations by SquareMean after the caller supplies positions."""
from std.benchmark import keep
from std.testing import assert_equal
from measure import begin, check_counter, end
from mojj.incremental import SquareMean


def main() raises:
    check_counter()
    print("length,revision,touches,calls,bytes")
    for n in [5, 4096, 1048576]:
        var values = List[Float64](length=n, fill=1.)
        var state = SquareMean()
        _ = state.update(0, values)
        var edits = List[Int](capacity=n + 2)
        edits.append(0)
        for i in range(n):
            edits.append(n - 1 - i)
        edits.append(n - 1)
        for revision in range(1, 4):
            values[0] = Float64(revision)
            keep(edits.unsafe_ptr())
            keep(values.unsafe_ptr())
            begin(True)
            var answer = state.update_touched(revision - 1, revision, values, edits)
            var counts = end()
            assert_equal(answer, Float64(n - 1 + revision * revision) / Float64(n))
            assert_equal(state.rebuilds, 1)
            assert_equal(counts[2], UInt64(0))
            assert_equal(counts[0], UInt64(0))
            assert_equal(counts[1], UInt64(0))
            print(n, revision, len(edits), counts[0], counts[1], sep=",")
