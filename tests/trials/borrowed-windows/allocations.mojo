"""Isolate the input copy using the same output kernel in both scopes."""
from std.benchmark import keep
from std.testing import assert_equal

import mojj as jj
from measure import begin, end
from windows import sliding


@no_inline
def copied[origin: Origin[mut=False]](
    view: jj.StridedView[origin], width: Int,
) raises -> List[Float64]:
    var source = view.materialize()
    return sliding(jj.StridedView(source, 0, len(source)), width)


def measure_view(n: Int, width: Int, stride: Int) raises:
    var data = List[Float64](capacity=2 * n)
    for i in range(2 * n):
        data.append(Float64(i))
    var start = 2 * n - 1 if stride < 0 else 0
    var view = jj.StridedView(data, start, n, stride)
    var expected_bytes = UInt64(8 * (n - width + 1))
    for sample in range(3):
        data[start] += 1
        begin(True)
        var result = sliding(view, width)
        var direct = end()
        begin(True)
        var reference = copied(view, width)
        var materialized = end()
        keep(result.unsafe_ptr())
        keep(reference.unsafe_ptr())
        assert_equal(result, reference)
        assert_equal(direct[0], UInt64(1))
        assert_equal(direct[1], expected_bytes)
        assert_equal(direct[2], UInt64(0))
        assert_equal(materialized[0], UInt64(2))
        assert_equal(materialized[1], expected_bytes + UInt64(8 * n))
        assert_equal(materialized[2], UInt64(0))
        if sample == 0:
            print(n, width, stride, direct[0], direct[1], materialized[0],
                  materialized[1], sep=",")


def main() raises:
    begin(False)
    var control = List[Float64](length=64, fill=1.0)
    var disabled = end()
    keep(control.unsafe_ptr())
    assert_equal(disabled[0], UInt64(0))
    begin(True)
    var empty = end()
    assert_equal(empty[0], UInt64(0))
    begin(True)
    var positive = List[Float64](length=64, fill=1.0)
    var counts = end()
    keep(positive.unsafe_ptr())
    assert_equal(counts[0], UInt64(1))
    assert_equal(counts[1], UInt64(512))
    assert_equal(counts[2], UInt64(0))
    print("length,width,stride,borrowed_calls,borrowed_bytes,copied_calls,copied_bytes")
    for stride in List[Int]([2, -2, 0]):
        measure_view(32, 3, stride)
        measure_view(8192, 15, stride)
