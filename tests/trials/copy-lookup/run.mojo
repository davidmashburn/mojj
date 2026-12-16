"""Independent copy-row requests: count metadata writes and endpoint tests."""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_true

from mojj.arrays import Copy, Iota, _output_size
from mojj.nouns import Noun, shape_size
from models import controls, result_shape, list_map_guard


struct Mode:
    comptime MAP = 0
    comptime PREFIX = 1
    comptime SCAN = 2


def same_atom(actual: Noun, expected: Noun) raises:
    assert_true(actual.dtype == expected.dtype)
    if expected.is_float64():
        assert_equal(bitcast[DType.uint64](actual.as_float()), bitcast[DType.uint64](expected.as_float()))
    elif expected.is_bool():
        assert_equal(actual.as_bool(), expected.as_bool())
    else:
        assert_equal(actual.as_int(), expected.as_int())


def batch[mode: Int](x: Noun, source: Noun, queries: List[Int], offsets: List[Int], expected: Noun,
                    full_oracle: Bool, label: String, mut writes: Int, mut comparisons: Int) raises:
    # Admission and output validation happen even for an empty request list.
    var counts = controls(x)
    var dims = result_shape(counts, x.is_scalar(), source)
    var size = _output_size(dims, source.dtype)
    assert_equal(len(queries), len(offsets))
    var metadata = List[Int]()
    writes = 0
    comparisons = 0
    if size > 0:
        comptime if mode == Mode.MAP:
            list_map_guard(dims[0])
            var items = len(counts) if source.is_scalar() and not x.is_scalar() else 1 if source.is_scalar() else source.axis_length(0)
            for item in range(items):
                for _ in range(counts[0] if x.is_scalar() else counts[item]):
                    metadata.append(0 if source.is_scalar() else item)
                    writes += 1
        elif mode == Mode.PREFIX:
            if not x.is_scalar():
                var end = 0
                for count in counts:
                    end += count
                    metadata.append(end)
                    writes += 1
    var width = 0
    if size > 0:
        var tail = List[Int]()
        for axis in range(1, len(dims)):
            tail.append(dims[axis])
        width = shape_size(tail)
    for request in range(len(queries)):
        var row = queries[request]
        if row < 0 or row >= dims[0]:
            raise Error("copy lookup row is out of range")
        if width == 0:
            raise Error("copy lookup requires a nonempty trailing cell")
        var item: Int
        comptime if mode == Mode.MAP:
            item = metadata[row]
        else:
            if x.is_scalar():
                item = row // counts[0]
            else:
                comptime if mode == Mode.PREFIX:
                    var lower = 0
                    var upper = len(metadata)
                    while lower < upper:
                        var middle = lower + (upper - lower) // 2
                        comparisons += 1
                        if metadata[middle] <= row:
                            lower = middle + 1
                        else:
                            upper = middle
                    item = lower
                else:
                    var end = 0
                    item = 0
                    for i in range(len(counts)):
                        end += counts[i]
                        comparisons += 1
                        if row < end:
                            item = i
                            break
        var offset = offsets[request]
        if offset < 0 or offset >= width:
            raise Error("copy lookup trailing offset is out of range")
        var actual = source.at(0 if source.is_scalar() else item * width + offset)
        var oracle = expected.at(row * width + offset if full_oracle else request)
        same_atom(actual, oracle)
    if label:
        print(label, "mode", mode, "controls", len(counts), "rows", dims[0],
              "queries", len(queries), "metadata writes", writes, "endpoint comparisons", comparisons)


def orders[mode: Int](x: Noun, source: Noun, monotone: List[Int], scattered: List[Int], name: String) raises:
    var expected = Copy.dyad(x, source)
    var width = expected.length() // expected.axis_length(0)
    var monotone_offsets = List[Int]()
    var scattered_offsets = List[Int]()
    for i in range(len(monotone)):
        monotone_offsets.append(i % width)
    for i in range(len(scattered)):
        scattered_offsets.append(monotone_offsets[(17 * i + 5) % 64])
    var expected_writes = 0
    var expected_comparisons = 0
    comptime if mode == Mode.MAP:
        expected_writes = 112 if x.is_scalar() else 32
    elif mode == Mode.PREFIX:
        if not x.is_scalar():
            expected_writes = 16
            expected_comparisons = 256
    else:
        if not x.is_scalar():
            expected_comparisons = 604
    var writes = 0
    var comparisons = 0
    batch[mode](x, source, monotone, monotone_offsets, expected, True, name + " monotone", writes, comparisons)
    assert_equal(writes, expected_writes)
    assert_equal(comparisons, expected_comparisons)
    batch[mode](x, source, scattered, scattered_offsets, expected, True, name + " scattered", writes, comparisons)
    assert_equal(writes, expected_writes)
    assert_equal(comparisons, expected_comparisons)


def all_orders(x: Noun, source: Noun, rows: Int, name: String) raises:
    var monotone = List[Int]()
    var scattered = List[Int]()
    for i in range(64):
        monotone.append(i * rows // 64)
    # 17 is coprime to 64: exactly the same query multiset, in a new order.
    for i in range(64):
        scattered.append(monotone[(17 * i + 5) % 64])
    orders[Mode.MAP](x, source, monotone, scattered, name)
    orders[Mode.PREFIX](x, source, monotone, scattered, name)
    orders[Mode.SCAN](x, source, monotone, scattered, name)


def rejected[mode: Int](x: Noun, source: Noun, expected: String) raises:
    var diagnostic: String = ""
    var writes = 0
    var comparisons = 0
    try:
        batch[mode](x, source, List[Int](), List[Int](), Noun(0), True, "", writes, comparisons)
    except err:
        diagnostic = String(err)
    assert_equal(diagnostic, expected)


def invalid_controls(x: Noun, source: Noun, expected: String) raises:
    var diagnostic: String = ""
    try:
        _ = Copy.dyad(x, source)
    except err:
        diagnostic = String(err)
    assert_equal(diagnostic, expected)
    rejected[Mode.MAP](x, source, expected)
    rejected[Mode.PREFIX](x, source, expected)
    rejected[Mode.SCAN](x, source, expected)


def main() raises:
    var counts = Noun(List[Int]([0, 0, 8, 0, 2, 0, 0, 6, 0, 0, 0, 2, 0, 14, 0, 0]))
    all_orders(counts, Iota.monad(Noun(List[Int]([16, 4]))), 32, "duplicate-endpoints")
    all_orders(Noun(7), Iota.monad(Noun(List[Int]([16, 4]))), 112, "scalar-count")
    all_orders(counts, Noun(-0.0), 32, "scalar-source")
    var huge_count = Int.MAX // 2
    var huge_source = Noun(List[Bool]([True, False]))
    var requests = List[Int]([0, huge_count - 1, huge_count, 2 * huge_count - 1])
    var expected = Noun(List[Bool]([True, True, False, False]))
    var writes = 0
    var comparisons = 0
    var offsets = List[Int](length=4, fill=0)
    batch[Mode.PREFIX](Noun(huge_count), huge_source, requests, offsets, expected, False, "huge-bool", writes, comparisons)
    assert_equal(writes, 0)
    assert_equal(comparisons, 0)
    batch[Mode.SCAN](Noun(huge_count), huge_source, requests, offsets, expected, False, "huge-bool", writes, comparisons)
    assert_equal(writes, 0)
    assert_equal(comparisons, 0)
    rejected[Mode.MAP](Noun(huge_count), huge_source, "list of source items exceeds Int byte range")
    # No native call constructs the huge logical result.
    var empty = Noun(List[Bool]()).with_shape([Int.MAX, 0])
    var no_queries = List[Int]()
    batch[Mode.MAP](Noun(1), empty, no_queries, no_queries, Noun(0), True, "empty-huge", writes, comparisons)
    assert_equal(writes, 0)
    assert_equal(comparisons, 0)
    batch[Mode.PREFIX](Noun(1), empty, no_queries, no_queries, Noun(0), True, "empty-huge", writes, comparisons)
    assert_equal(writes, 0)
    assert_equal(comparisons, 0)
    batch[Mode.SCAN](Noun(1), empty, no_queries, no_queries, Noun(0), True, "empty-huge", writes, comparisons)
    assert_equal(writes, 0)
    assert_equal(comparisons, 0)
    invalid_controls(Noun(0.5), huge_source, "copy requires an integer within Int64 range")
    invalid_controls(Noun(-1), empty, "copy counts must be nonnegative")
    invalid_controls(Noun(List[Int]([1])), huge_source, "copy count and item lengths disagree")
    invalid_controls(Noun(Int.MAX), huge_source, "copy result exceeds Int64 range")
    invalid_controls(Noun(List[Int]([Int.MAX, 1])), huge_source, "Int overflow in copy")
    print("passed 1152 feasible oracle lookups, 8 huge logical Bool lookups, 3 empty batches")
    print("passed 5 invalid controls with zero queries for all candidates and native")
