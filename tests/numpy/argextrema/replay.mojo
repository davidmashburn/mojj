from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true
from mojj.nouns import Noun
from mojj import numpy_argmax, numpy_argmin


def main() raises:
    var near = 1 << 53
    var exact: List[Int] = [near + 1, near, near + 1, Int.MAX, Int.MIN, Int.MIN]
    var ints = Noun(exact).with_shape([2, 3])
    assert_equal(numpy_argmin(ints).as_int(), 4)
    assert_equal(numpy_argmax(ints).as_int(), 3)
    var rows = numpy_argmin(ints, -1, keepdims=True)
    assert_true(rows.is_int())
    assert_equal(rows.dims(), [2, 1])
    assert_equal(rows.int_values, [1, 1])
    assert_equal(numpy_argmax(ints, 0).int_values, [1, 0, 0])
    var scalar = numpy_argmin(Noun(-0.), -1, keepdims=True)
    assert_true(scalar.is_scalar() and scalar.is_int())
    assert_equal(scalar.as_int(), 0)
    var nan1 = bitcast[DType.float64](UInt64(0xfff0000000001234))
    var nan2 = bitcast[DType.float64](UInt64(0x7ff8000000009876))
    var floats: List[Float64] = [-0., 0., 1., nan1, nan2, -1.]
    var y = Noun.from_owned_float64(floats^).with_shape([2, 3])
    assert_equal(numpy_argmin(y, -1).int_values, [0, 0])
    assert_equal(numpy_argmax(y, -1).int_values, [2, 0])
    assert_equal(numpy_argmin(y).as_int(), 3)
    assert_equal(numpy_argmax(y, keepdims=True).dims(), [1, 1])
    var zeros: List[Float64] = [0., -0., -0., 0.]
    assert_equal(numpy_argmax(Noun(zeros)).as_int(), 0)
    assert_equal(numpy_argmin(Noun(zeros)).as_int(), 0)

    var empty = Noun(List[Int]()).with_shape([0, 3])
    assert_equal(numpy_argmin(empty, -1).dims(), [0])
    assert_equal(numpy_argmax(empty, -1, keepdims=True).dims(), [0, 1])
    with assert_raises(contains="empty sequence"):
        _ = numpy_argmin(empty, 0)
    with assert_raises(contains="empty sequence"):
        _ = numpy_argmax(empty)
    var huge = empty.with_shape([0, Int.MAX, Int.MAX, 1])
    assert_equal(numpy_argmin(huge, -1).dims(), [0, Int.MAX, Int.MAX])
    with assert_raises(contains="empty sequence"):
        _ = numpy_argmax(huge, 0)
    for axis in [Int.MIN, Int.MAX, -2, 1]:
        with assert_raises(contains="axis out of range"):
            _ = numpy_argmax(Noun(0), axis)
    assert_equal(numpy_argmin(Noun(True)).as_int(), 0)
    assert_equal(numpy_argmax(Noun(False), 0).as_int(), 0)
    var bits: List[Bool] = [False, True, True, True, False, True]
    var mask = Noun(bits).with_shape([2, 3])
    assert_equal(numpy_argmax(mask).as_int(), 1)
    assert_equal(numpy_argmin(mask, -1).int_values, [0, 1])
    var cols = numpy_argmax(mask, 0, keepdims=True)
    assert_equal(cols.dims(), [1, 3])
    assert_equal(cols.int_values, [1, 0, 0])
    mask.int_values.append(0)
    with assert_raises(contains="malformed"):
        _ = numpy_argmin(mask)
    empty.rank = 3
    with assert_raises(contains="malformed"):
        _ = numpy_argmin(empty)
    y.int_values.append(4)
    with assert_raises(contains="malformed"):
        _ = numpy_argmax(y)
