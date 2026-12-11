"""Verify Float64 broadcast results, signed specials, layout validation and input preservation."""

from std.math import inf, isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from std.collections import List

from mojj.nouns import Noun
import mojj as jj
from mojj import scipy_special_entr, scipy_special_rel_entr, scipy_special_xlog1py, scipy_special_xlogy


def same(actual: Noun, expected: Noun) raises:
    assert_true(actual.same_shape(expected))
    if actual.is_scalar():
        if isnan(expected.float_value):
            assert_true(isnan(actual.float_value))
        else:
            assert_equal(actual.float_value, expected.float_value)
    else:
        assert_equal(actual.dims(), expected.dims())
        assert_equal(len(actual.float_values), len(expected.float_values))
        for i in range(len(actual.float_values)):
            var e = expected.float_values[i]
            var a = actual.float_values[i]
            assert_true(isnan(e) and isnan(a) or a == e)


def main() raises:
    var positive_inf = inf[DType.float64]()
    var snan_bits = UInt64(0xfff0000000012345)
    var snan = bitcast[DType.float64](snan_bits)
    var neg_zero = UInt64(0x8000000000000000)
    var min_positive = bitcast[DType.float64](UInt64(1))
    assert_equal(bitcast[DType.uint64](scipy_special_entr(Noun(-0.)).float_value), UInt64(0))
    assert_equal(bitcast[DType.uint64](scipy_special_entr(Noun(1.)).float_value), neg_zero)
    assert_equal(bitcast[DType.uint64](scipy_special_entr(Noun(snan)).float_value), snan_bits)
    for y in [-positive_inf, -0., 0., -1., 1., positive_inf]:
        assert_equal(bitcast[DType.uint64](scipy_special_xlogy(Noun(-0.), Noun(y)).float_value), UInt64(0))
        assert_equal(bitcast[DType.uint64](scipy_special_xlog1py(Noun(-0.), Noun(y)).float_value), UInt64(0))
    assert_true(isnan(scipy_special_xlogy(Noun(0.), Noun(snan)).float_value))
    assert_true(isnan(scipy_special_xlog1py(Noun(-0.), Noun(snan)).float_value))
    assert_equal(bitcast[DType.uint64](scipy_special_xlog1py(Noun(1.), Noun(-0.)).float_value), neg_zero)
    assert_equal(bitcast[DType.uint64](scipy_special_xlogy(Noun(-1.), Noun(1.)).float_value), neg_zero)
    assert_equal(scipy_special_rel_entr(Noun(0.), Noun(-1.)).float_value, positive_inf)
    assert_equal(scipy_special_rel_entr(Noun(1.), Noun(positive_inf)).float_value, -positive_inf)
    assert_true(isnan(scipy_special_rel_entr(Noun(positive_inf), Noun(positive_inf)).float_value))
    var below_one = bitcast[DType.float64](UInt64(0x3fefffffffffffff))
    var near_one = scipy_special_rel_entr(Noun(1.), Noun(below_one)).float_value
    assert_true(abs(bitcast[DType.int64](near_one) - Int64(0x3ca0000000000000)) <= 1)
    assert_equal(scipy_special_xlog1py(Noun(1.), Noun(min_positive)).float_value, min_positive)

    var left = Noun(List[Float64]([0., 1., 2., -1., -0., 4.])).with_shape([2, 1, 3])
    var right = Noun(List[Float64]([1., 2., -1., snan])).with_shape([1, 4, 1])
    var ent = scipy_special_entr(left)
    var rel = scipy_special_rel_entr(left, right)
    var xy = scipy_special_xlogy(left, right)
    var xy1 = scipy_special_xlog1py(left, right)
    assert_equal(ent.dims(), [2, 1, 3])
    assert_equal(rel.dims(), [2, 4, 3])
    assert_equal(xy.dims(), rel.dims())
    assert_equal(xy1.dims(), rel.dims())
    for i in range(2):
        for j in range(4):
            for k in range(3):
                var x = Noun(left.float_values[3 * i + k])
                var y = Noun(right.float_values[j])
                var flat = (4 * i + j) * 3 + k
                var expected = scipy_special_rel_entr(x, y).float_value
                assert_true(isnan(expected) and isnan(rel.float_values[flat]) or rel.float_values[flat] == expected)
                expected = scipy_special_xlogy(x, y).float_value
                assert_true(isnan(expected) and isnan(xy.float_values[flat]) or xy.float_values[flat] == expected)
                expected = scipy_special_xlog1py(x, y).float_value
                assert_true(isnan(expected) and isnan(xy1.float_values[flat]) or xy1.float_values[flat] == expected)
    xy.float_values[0] = 42.
    ent.float_values[0] = 17.
    assert_equal(left.float_values[0], 0.)
    assert_equal(bitcast[DType.uint64](right.float_values[3]), snan_bits)
    assert_equal(scipy_special_xlogy(Noun(-1.), left).dims(), left.dims())
    assert_equal(scipy_special_xlogy(right, Noun(2.)).dims(), right.dims())
    var high = Noun(List[Float64]([1.])).with_shape(List[Int](length=64, fill=1))
    assert_equal(scipy_special_entr(high).dims(), high.dims())
    assert_equal(scipy_special_rel_entr(high, Noun(1.)).dims(), high.dims())
    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    assert_equal(scipy_special_entr(empty).dims(), [2, 0, 3])
    assert_equal(scipy_special_xlogy(empty, left).dims(), [2, 0, 3])
    var tall = Noun(List[Float64]()).with_shape([1 << 31, 1, 0])
    var wide = Noun(List[Float64]()).with_shape([1, 1 << 31, 0])
    with assert_raises(contains="byte count"):
        _ = scipy_special_xlog1py(tall, wide)
    var too_high = Noun(List[Float64]([1.])).with_shape(List[Int](length=65, fill=1))
    with assert_raises(contains="64 dimensions"):
        _ = scipy_special_entr(too_high)
    with assert_raises(contains="64 dimensions"):
        _ = scipy_special_rel_entr(Noun(1.), too_high)
    with assert_raises(contains="broadcast shape mismatch"):
        _ = scipy_special_xlogy(left, Noun(List[Float64]([1., 2.])))
    with assert_raises(contains="Float64"):
        _ = scipy_special_xlog1py(Noun(1), empty)
    with assert_raises(contains="Float64"):
        _ = scipy_special_entr(Noun(True))
    var malformed = empty.copy()
    malformed._dimensions[1] = 2
    with assert_raises(contains="malformed"):
        _ = scipy_special_rel_entr(left, malformed)

    var x = Noun(1.)
    var y = Noun(2.)
    same(jj.Expr["scipy.special.rel_entr"].dyad(x, y), scipy_special_rel_entr(x, y))
    same(jj.Expr["scipy.special.xlogy"].dyad(x, y), scipy_special_xlogy(x, y))
    same(jj.Expr["scipy.special.xlog1py"].dyad(x, y), scipy_special_xlog1py(x, y))
    same(jj.Expr["scipy.special.rel_entr"].dyad(left, right), scipy_special_rel_entr(left, right))
    same(jj.Expr["scipy.special.xlogy"].dyad(left, right), scipy_special_xlogy(left, right))
    same(jj.Expr["scipy.special.xlog1py"].dyad(left, right), scipy_special_xlog1py(left, right))
    same(jj.Expr["scipy.special.xlogy"].dyad(empty, left), scipy_special_xlogy(empty, left))
    assert_equal(jj.Expr["scipy.special.rel_entr"].describe(), "scipy.special.rel_entr")
    assert_equal(jj.Expr["scipy.special.xlogy"].describe(), "scipy.special.xlogy")
    assert_equal(jj.Expr["scipy.special.xlog1py"].describe(), "scipy.special.xlog1py")
    with assert_raises(contains="requires two arguments"):
        _ = jj.Expr["scipy.special.rel_entr"].monad(x)
    with assert_raises(contains="requires two arguments"):
        _ = jj.Expr["scipy.special.xlogy"].monad(x)
    with assert_raises(contains="broadcast shape mismatch"):
        _ = jj.Expr["scipy.special.xlogy"].dyad(left, Noun(List[Float64]([1., 2.])))
    comptime assert jj.Expr["scipy.special.xlogy axis 0"].ast.error != ""
    print("entr, rel_entr, xlogy, and xlog1py replay passed")
