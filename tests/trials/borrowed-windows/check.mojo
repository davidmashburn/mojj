"""Compare borrowed windows against the materialized Mojj expression."""
from std.math import inf, isnan, nan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

import mojj as jj
from windows import sliding, write_back


def compare[origin: Origin[mut=False]](
    view: jj.StridedView[origin], width: Int,
) raises:
    var input = jj.Noun.from_owned_float64(view.materialize())
    var expected = jj.Expr["sum prefix"].dyad(jj.Noun(width), input)
    var actual = sliding(view, width)
    assert_true(expected.is_vector() and expected.is_float64())
    assert_equal(len(actual), expected.length())
    for i in range(len(actual)):
        var atom = expected.float_values[i]
        if isnan(atom):
            assert_true(isnan(actual[i]))
        else:
            assert_equal(bitcast[DType.uint64](actual[i]), bitcast[DType.uint64](atom))


def check_strides() raises:
    var values: List[Float64] = [1.0e16, -1.0e16, 1, -0.0, -0.0, 2, -3]
    for stride in range(-3, 4):
        for start in range(len(values)):
            var count = 7
            if stride < 0:
                count = 1 + start // -stride
            elif stride > 0:
                count = 1 + (len(values) - 1 - start) // stride
            var view = jj.StridedView(values, start, count, stride)
            for width in range(1, count + 2):
                compare(view, width)
    compare(jj.StridedView(values, len(values), 0, Int.MAX), 3)
    compare(jj.StridedView(values, 3, 1, Int.MIN), 1)
    var infinity = inf[DType.float64]()
    var exceptional: List[Float64] = [infinity, -infinity, 1, nan[DType.float64]()]
    compare(jj.StridedView(exceptional, 0, 4), 2)
    with assert_raises(contains="positive width"):
        _ = sliding(jj.StridedView(values, 0, 3), 0)
    with assert_raises(contains="positive width"):
        _ = sliding(jj.StridedView(values, 0, 3), -2)


def check_owner() raises:
    var values: List[Float64] = [1, 2, 3, 4, 5]
    var forward = jj.StridedView(values, 0, 3, 2)
    var reverse = jj.StridedView(values, 4, 3, -2)
    var repeated = jj.StridedView(values, 4, 3, 0)
    var snapshot = sliding(reverse, 2)
    values[2] = 10
    assert_equal(sliding(reverse, 2), List[Float64]([15.0, 11.0]))
    var previous = Int(values.unsafe_ptr())
    for i in range(1024):
        values.append(Float64(i))
    assert_true(previous != Int(values.unsafe_ptr()))
    values[4] = 11
    assert_equal(sliding(reverse, 2), List[Float64]([21.0, 11.0]))
    assert_equal(snapshot, List[Float64]([8.0, 4.0]))
    compare(forward, 2)
    compare(reverse, 2)
    compare(repeated, 2)
    while len(values) > 4:
        _ = values.pop()
    with assert_raises(contains="view source has shrunk"):
        _ = forward.materialize()
    with assert_raises(contains="view source has shrunk"):
        _ = sliding(forward, 2)
    with assert_raises(contains="view source has shrunk"):
        _ = sliding(reverse, 4)
    with assert_raises(contains="view source has shrunk"):
        _ = sliding(repeated, 1)
    values.append(8)
    compare(forward, 3)
    compare(reverse, 3)
    compare(repeated, 3)


def check_overlap() raises:
    var data: List[Float64] = [1, 2, 3, 4, 5]
    # Writing [3, 5, 7, 9] directly to index 1 would clobber the next read.
    write_back(data, 0, 5, 1, 2, 1)
    assert_equal(data, List[Float64]([1.0, 3.0, 5.0, 7.0, 9.0]))
    write_back(data, 4, 5, -1, 2, 0)
    assert_equal(data, List[Float64]([16.0, 12.0, 8.0, 4.0, 9.0]))
    write_back(data, 1, 4, 0, 2, 1)
    assert_equal(data, List[Float64]([16.0, 24.0, 24.0, 24.0, 9.0]))
    var saved = data.copy()
    with assert_raises(contains="output does not fit"):
        write_back(data, 0, 5, 1, 2, 2)
    assert_equal(data, saved)


def main() raises:
    check_strides()
    check_owner()
    check_overlap()
    print("borrowed sliding windows passed")
