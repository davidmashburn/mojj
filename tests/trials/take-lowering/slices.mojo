"""Time public take/drop after checking every atom against a coordinate oracle."""

from std.collections import List
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns
from mojj._verb_base import Verb
from mojj.arrays import Drop, Take
from mojj.nouns import Noun

comptime CALLS = 7


def check_and_time[Op: Verb](
    label: String, source: Noun, counts: List[Int], shape: List[Int],
    row_start: Int, col_start: Int,
) raises:
    var controls = Noun(counts)
    var result = Op.dyad(controls, source)
    assert_equal(result.dims(), shape)
    assert_true(result.dtype == source.dtype)
    var dims = source.dims()
    for i in range(result.length()):
        var row = i // shape[1] + row_start
        var col = i % shape[1] + col_start
        var expected = 0.0
        if 0 <= row < dims[0] and 0 <= col < dims[1]:
            expected = source.at(row * dims[1] + col).as_float()
        assert_equal(result.at(i).as_float(), expected)
    var sink = 0.0
    var start = perf_counter_ns()
    for i in range(CALLS):
        var batch = Op.dyad(controls, source)
        sink += batch.at(batch.length() // 2 + i).as_float()
    var elapsed = Int(perf_counter_ns() - start)
    assert_true(sink > 0)
    print(label, dims[1], elapsed // CALLS)


def cases(label: String, source: Noun) raises:
    var dims = source.dims()
    var h = dims[0]
    var w = dims[1]
    var y = h // 4
    var x = w // 4
    check_and_time[Take](label + "-take", source, [h-y, x-w], [h-y, w-x], 0, x)
    check_and_time[Take](label + "-pad", source, [-h-y, w+x], [h+y, w+x], -y, 0)
    check_and_time[Drop](label + "-drop", source, [-y, x], [h-y, w-x], 0, x)


def main() raises:
    for width in [4, 256]:
        var shape = List[Int]([32768 // width, width])
        var ints = List[Int]()
        var floats = List[Float64]()
        var bools = List[Bool]()
        for i in range(32768):
            ints.append(i + 1)
            floats.append(Float64(i) + 0.5)
            bools.append(i % 3 != 0)
        cases("Int64", Noun(ints).with_shape(shape))
        cases("Float64", Noun(floats).with_shape(shape))
        cases("Bool", Noun(bools).with_shape(shape))
