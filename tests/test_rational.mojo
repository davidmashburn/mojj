"""Exact coefficient arithmetic, normalization, and checked storage boundaries."""

from mojj._rational import _Rat
from std.testing import assert_equal, assert_raises, assert_true


def _assert_rat(value: _Rat, num: Int, den: Int = 1) raises:
    assert_equal(value.num, num)
    assert_equal(value.den, den)


def test_normalization() raises:
    _assert_rat(_Rat(7), 7)
    _assert_rat(_Rat(6, 8), 3, 4)
    _assert_rat(_Rat(-6, 8), -3, 4)
    _assert_rat(_Rat(6, -8), -3, 4)
    _assert_rat(_Rat(-6, -8), 3, 4)
    _assert_rat(_Rat(0, -8), 0)
    _assert_rat(_Rat(0, Int.MIN), 0)
    _assert_rat(_Rat(Int.MIN), Int.MIN)
    _assert_rat(_Rat(Int.MIN, Int.MIN), 1)
    _assert_rat(_Rat(Int.MIN, 2), Int.MIN // 2)
    _assert_rat(_Rat(2, Int.MIN), -1, Int.MAX // 2 + 1)
    with assert_raises(contains="denominator"):
        _ = _Rat(1, 0)
    with assert_raises(contains="denominator"):
        _ = _Rat(0, 0)
    with assert_raises(contains="overflow"):
        _ = _Rat(Int.MIN, -1)
    with assert_raises(contains="overflow"):
        _ = _Rat(1, Int.MIN)


def test_arithmetic() raises:
    _assert_rat(_Rat(1, 6).add(_Rat(1, 3)), 1, 2)
    _assert_rat(_Rat(1, 6).sub(_Rat(1, 3)), -1, 6)
    _assert_rat(_Rat(-2, 3).mul(_Rat(9, 10)), -3, 5)
    _assert_rat(_Rat(-2, 3).div(_Rat(-4, 5)), 5, 6)
    _assert_rat(_Rat(2, 3).sub(_Rat(2, 3)), 0)
    _assert_rat(_Rat(0).mul(_Rat(Int.MIN)), 0)
    _assert_rat(_Rat(0).div(_Rat(Int.MIN)), 0)
    with assert_raises(contains="division by zero"):
        _ = _Rat(1, 2).div(_Rat(0))
    with assert_raises(contains="division by zero"):
        _ = _Rat(0).div(_Rat(0))


def test_boundaries() raises:
    # Intermediate products exceed Int, but their normalized results fit.
    _assert_rat(_Rat(1, Int.MAX).add(_Rat(1, Int.MAX)), 2, Int.MAX)
    _assert_rat(_Rat(Int.MAX, 2).add(_Rat(Int.MAX, 2)), Int.MAX)
    _assert_rat(_Rat(Int.MIN, 3).sub(_Rat(Int.MIN, 3)), 0)
    _assert_rat(_Rat(Int.MAX, 2).mul(_Rat(2, Int.MAX)), 1)
    _assert_rat(_Rat(Int.MIN).div(_Rat(Int.MIN)), 1)
    _assert_rat(_Rat(1, Int.MAX).div(_Rat(1, Int.MAX)), 1)
    _assert_rat(_Rat(Int.MIN).add(_Rat(Int.MAX)), -1)
    _assert_rat(_Rat(Int.MIN).sub(_Rat(Int.MIN)), 0)
    _assert_rat(_Rat(Int.MIN, Int.MAX).sub(_Rat(Int.MIN, Int.MAX)), 0)
    _assert_rat(
        _Rat(Int.MAX, Int.MAX - 1).add(_Rat(Int.MAX, Int.MAX - 1)),
        Int.MAX, (Int.MAX - 1) // 2,
    )
    # Adjacent integers remain distinct beyond Float64's consecutive integer range.
    _assert_rat(_Rat(9007199254740993).sub(_Rat(9007199254740992)), 1)

    with assert_raises(contains="overflow"):
        _ = _Rat(Int.MAX).add(_Rat(1))
    with assert_raises(contains="overflow"):
        _ = _Rat(Int.MIN).add(_Rat(-1))
    with assert_raises(contains="overflow"):
        _ = _Rat(Int.MIN).sub(_Rat(1))
    with assert_raises(contains="overflow"):
        _ = _Rat(Int.MAX).sub(_Rat(-1))
    with assert_raises(contains="overflow"):
        _ = _Rat(Int.MIN).mul(_Rat(-1))
    with assert_raises(contains="overflow"):
        _ = _Rat(Int.MAX).mul(_Rat(2))
    with assert_raises(contains="overflow"):
        _ = _Rat(Int.MIN).div(_Rat(-1))
    with assert_raises(contains="overflow"):
        _ = _Rat(1).div(_Rat(Int.MIN))
    with assert_raises(contains="overflow"):
        _ = _Rat(1, Int.MAX).mul(_Rat(1, 2))
    with assert_raises(contains="overflow"):
        _ = _Rat(1, Int.MAX).add(_Rat(1, Int.MAX - 1))
    with assert_raises(contains="overflow"):
        _ = _Rat(Int.MIN, Int.MAX).add(_Rat(Int.MIN, Int.MAX))
    with assert_raises(contains="overflow"):
        _ = _Rat(Int.MAX, Int.MAX - 2).add(_Rat(Int.MAX, Int.MAX - 2))


def test_small_cross_products() raises:
    # Verify identities against small integer arithmetic, without a rounded oracle.
    for a in range(-4, 5):
        for b in range(1, 5):
            for c in range(-4, 5):
                for d in range(1, 5):
                    var left = _Rat(a, b)
                    var right = _Rat(c, d)
                    var added = left.add(right)
                    var subtracted = left.sub(right)
                    var multiplied = left.mul(right)
                    assert_equal(added.num * b * d, (a * d + c * b) * added.den)
                    assert_equal(subtracted.num * b * d, (a * d - c * b) * subtracted.den)
                    assert_equal(multiplied.num * b * d, a * c * multiplied.den)
                    assert_true(added.den > 0 and subtracted.den > 0 and multiplied.den > 0)
                    if c != 0:
                        var divided = left.div(right)
                        assert_equal(divided.num * b * c, a * d * divided.den)
                        assert_true(divided.den > 0)


def test_description_and_real() raises:
    assert_equal(_Rat(0).describe(), "0")
    assert_equal(_Rat(-6, 3).describe(), "-2")
    assert_equal(_Rat(6, 8).describe(), "(3 / 4)")
    assert_equal(_Rat(-6, 8).describe(), "(-3 / 4)")
    assert_equal(_Rat(3, 4).real(), 0.75)
    assert_equal(_Rat(-2).real(), -2.0)


def main() raises:
    test_normalization()
    test_arithmetic()
    test_boundaries()
    test_small_cross_products()
    test_description_and_real()
    print("PASS test_rational")
