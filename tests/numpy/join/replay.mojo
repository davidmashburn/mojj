"""Owned join order, promotion, allocation bounds and invalid storage regressions."""

from std.memory import bitcast
from std.testing import assert_equal, assert_raises
from mojj.nouns import Noun, NounDType
from mojj import numpy_concatenate, numpy_stack


def main() raises:
    var inputs: List[Noun] = [
        Noun(List[Int]([1, 2, 3, 4])).with_shape([2, 2]),
        Noun(List[Bool]([False, True, True, False])).with_shape([2, 2]),
    ]
    assert_equal(numpy_concatenate(inputs).dims(), [4, 2])
    var cols = numpy_concatenate(inputs, -1)
    assert_equal(cols.dims(), [2, 4])
    assert_equal(cols.int_values, [1, 2, 0, 1, 3, 4, 1, 0])
    var depth = numpy_stack(inputs, -1)
    assert_equal(depth.dims(), [2, 2, 2])
    assert_equal(depth.int_values, [1, 0, 2, 1, 3, 1, 4, 0])
    cols.int_values[0] = -1
    assert_equal(inputs[0].int_values[0], 1)
    inputs[0].int_values[0] = 70
    assert_equal(depth.int_values[0], 1)

    var snan = UInt64(0xfff000000000002a)
    var scalars: List[Noun] = [Noun(True), Noun(Int.MAX), Noun(bitcast[DType.float64](snan))]
    var joined = numpy_stack(scalars)
    assert_equal(joined.dims(), [3])
    assert_equal(joined.float_values[0], 1.)
    assert_equal(joined.float_values[1], 9223372036854775808.)
    assert_equal(bitcast[DType.uint64](joined.float_values[2]), snan)
    assert_equal(bitcast[DType.uint64](scalars[2].float_value), snan)
    assert_equal(numpy_concatenate(scalars, None).dims(), [3])
    with assert_raises(contains="at least one dimension"):
        _ = numpy_concatenate(scalars)
    with assert_raises(contains="out of range"):
        _ = numpy_stack(scalars, 1)
    scalars.append(Noun(List[Int]([3])))
    with assert_raises(contains="matching shapes"):
        _ = numpy_stack(scalars)
    assert_equal(numpy_concatenate(scalars, None).float_values[3], 3.)
    assert_equal(numpy_stack([Noun(True)], -1).bool_values, [True])

    var empty = List[Noun]()
    with assert_raises(contains="at least one input"):
        _ = numpy_concatenate(empty, None)
    with assert_raises(contains="at least one input"):
        _ = numpy_stack(empty)
    var limits: List[Noun] = [Noun(List[Bool]()).with_shape([0, Int.MAX])]
    assert_equal(numpy_concatenate(limits, 1).dims(), [0, Int.MAX])
    assert_equal(numpy_stack(limits, -1).dims(), [0, Int.MAX, 1])
    limits.append(Noun(List[Bool]()).with_shape([0, 1]))
    with assert_raises(contains="axis length overflows"):
        _ = numpy_concatenate(limits, 1)
    limits[1] = Noun(List[Float64]()).with_shape([0, 0])
    with assert_raises(contains="output shape byte count"):
        _ = numpy_concatenate(limits, 1)
    assert_equal(numpy_concatenate(limits, None).dims(), [0])
    limits[0] = Noun(List[Float64]()).with_shape([0, Int.MAX])
    with assert_raises(contains="input shape byte count"):
        _ = numpy_concatenate(limits, None)
    limits[0] = Noun(1).with_shape(List[Int](length=64, fill=1))
    limits[1] = limits[0].copy()
    assert_equal(numpy_concatenate(limits, -64).rank, 64)
    with assert_raises(contains="64 dimensions"):
        _ = numpy_stack(limits)
    with assert_raises(contains="out of range"):
        _ = numpy_concatenate(limits, Int.MIN)
    with assert_raises(contains="out of range"):
        _ = numpy_stack(limits, Int.MAX)
    var bad: List[Noun] = [Noun(List[Int]([1])), Noun(List[Int]([2]))]
    bad[1]._dimensions = [1]
    with assert_raises(contains="malformed Int64 noun shape"):
        _ = numpy_concatenate(bad, None)
    bad[1] = Noun(True)
    bad[1].int_values.append(3)
    with assert_raises(contains="malformed Bool noun storage"):
        _ = numpy_stack(bad)
    bad[1] = Noun(0)
    bad[1].rank = Int.MAX
    with assert_raises(contains="malformed Int64 noun shape"):
        _ = numpy_stack(bad, Int.MAX)
    bad[1].dtype = NounDType(99)
    with assert_raises(contains="requires a Bool noun"):
        _ = numpy_concatenate(bad, None)
    print("owned concatenate and stack replay passed")
