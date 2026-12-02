"""Check lane indexing, finite tail accuracy, infinities and malformed nouns."""

from std.math import inf, isnan, nan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj.nouns import Noun
from mojj import Expr, scipy_special_log_softmax, scipy_special_softmax


def _same(x: Noun, y: Noun) raises:
    assert_equal(x.dims(), y.dims())
    assert_true(x.dtype == y.dtype)
    if x.is_scalar():
        assert_equal(
            bitcast[DType.uint64](x.float_value), bitcast[DType.uint64](y.float_value)
        )
        return
    assert_equal(len(x.float_values), len(y.float_values))
    for i in range(len(x.float_values)):
        assert_equal(
            bitcast[DType.uint64](x.float_values[i]), bitcast[DType.uint64](y.float_values[i])
        )


def main() raises:
    var pinf = inf[DType.float64]()
    var ninf = -pinf
    var qnan = nan[DType.float64]()
    var max_finite = bitcast[DType.float64](UInt64(0x7fefffffffffffff))
    for axis in [0, -1]:
        for finite in [-0., 0., max_finite, -max_finite]:
            var p = scipy_special_softmax(Noun(finite), axis)
            var log_p = scipy_special_log_softmax(Noun(finite), axis)
            assert_true(p.is_scalar() and log_p.is_scalar())
            assert_equal(p.float_value, 1.)
            assert_equal(bitcast[DType.uint64](log_p.float_value), UInt64(0))
        for value in [qnan, pinf, ninf]:
            assert_true(isnan(scipy_special_softmax(Noun(value), axis).float_value))
            assert_true(isnan(scipy_special_log_softmax(Noun(value), axis).float_value))

    # A rounded logsumexp equals this peak and would give two zero log-probabilities.
    for peak in [max_finite, -max_finite, 1.e16]:
        var pair = Noun(List[Float64]([peak, peak]))
        assert_equal(scipy_special_softmax(pair).float_values, [.5, .5])
        assert_equal(scipy_special_log_softmax(pair).float_values,
                     [-0.6931471805599453, -0.6931471805599453])
    var rows = Noun(List[Float64]([0., 1000., 0., 1., 0., ninf])).with_shape([2, 3])
    var p = scipy_special_softmax(rows, -1)
    assert_equal(p.dims(), [2, 3])
    assert_equal(p.float_values[0], 0.)
    assert_equal(p.float_values[1], 1.)
    assert_equal(p.float_values[2], 0.)
    var log_p = scipy_special_log_softmax(rows, -1)
    assert_equal(log_p.float_values[0], -1000.)
    assert_equal(log_p.float_values[5], ninf)
    var col = scipy_special_softmax(rows, 0)
    assert_equal(col.dims(), [2, 3])
    assert_true(abs(col.float_values[0] - 0.2689414213699951) <= 6.e-17)
    assert_true(abs(col.float_values[3] - 0.7310585786300049) <= 1.2e-16)
    assert_equal(col.float_values[1], 1.)
    assert_equal(col.float_values[2], 1.)
    assert_equal(col.float_values[4], 0.)
    assert_equal(col.float_values[5], 0.)

    # Rounding the gap 700.8 before exp moves the tiny probability by 498 ULP.
    var wide = Noun(List[Float64]([-300.1, 400.7]))
    var wide_bits = bitcast[DType.int64](scipy_special_softmax(wide).float_values[0])
    assert_true(abs(wide_bits - Int64(0x00bf1c35796e0e42)) <= 2)
    var skew = Noun(List[Float64]([0., -40.]))
    assert_true(abs(scipy_special_log_softmax(skew).float_values[0] + 4.248354255291589e-18) < 1e-33)
    var tiny = List[Float64](length=513, fill=-746.)
    tiny[0] = 0.
    var tiny_logs = scipy_special_log_softmax(Noun(tiny^))
    assert_equal(bitcast[DType.uint64](tiny_logs.float_values[0]), UInt64(0x800000000000006c))

    var snan = UInt64(0xfff0000000000042)
    var mixed = Noun(List[Float64]([pinf, -1., ninf, ninf, pinf, bitcast[DType.float64](snan)])).with_shape([3, 2])
    var sp = scipy_special_softmax(mixed, 1)
    var sl = scipy_special_log_softmax(mixed, 1)
    for i in range(6):
        assert_true(isnan(sp.float_values[i]))
        if i == 1:
            assert_equal(sl.float_values[i], ninf)
        else:
            assert_true(isnan(sl.float_values[i]))
    assert_equal(bitcast[DType.uint64](mixed.float_values[5]), snan)

    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    for axis in [0, -1]:
        assert_equal(scipy_special_softmax(empty, axis).dims(), [2, 0, 3])
        assert_equal(scipy_special_log_softmax(empty, axis).dims(), [2, 0, 3])
    with assert_raises(contains="nonempty"):
        _ = scipy_special_softmax(empty)
    with assert_raises(contains="nonempty"):
        _ = scipy_special_log_softmax(empty, -2)
    for axis in [1, -2, Int.MIN, Int.MAX]:
        with assert_raises(contains="axis out of range"):
            _ = scipy_special_softmax(Noun(1.), axis)
    var high_rank = Noun(List[Float64]([1.])).with_shape(List[Int](length=65, fill=1))
    var huge_empty = Noun(List[Float64]()).with_shape([Int.MAX // 8 + 1, 0])
    with assert_raises(contains="at most 64"):
        _ = scipy_special_softmax(high_rank, 0)
    with assert_raises(contains="at most 64"):
        _ = scipy_special_log_softmax(high_rank, 0)
    with assert_raises(contains="byte count"):
        _ = scipy_special_softmax(huge_empty, 0)
    with assert_raises(contains="byte count"):
        _ = scipy_special_log_softmax(huge_empty, 0)
    with assert_raises(contains="Float64"):
        _ = scipy_special_log_softmax(Noun(1))
    var malformed = rows.copy()
    malformed._dimensions[0] = 0
    with assert_raises(contains="malformed"):
        _ = scipy_special_softmax(malformed)

    assert_equal(Expr["scipy_special_softmax"].describe(), "scipy_special_softmax")
    assert_equal(
        Expr["scipy_special_softmax axis 0"].describe(), "scipy_special_softmax axis 0"
    )
    assert_equal(
        Expr["scipy_special_softmax axis _1"].describe(),
        "scipy_special_softmax axis _1",
    )
    _same(Expr["scipy_special_softmax"].monad(wide), scipy_special_softmax(wide))
    _same(Expr["scipy_special_softmax"].monad(rows), scipy_special_softmax(rows))
    _same(
        Expr["scipy_special_softmax axis 0"].monad(rows),
        scipy_special_softmax(rows, 0),
    )
    _same(
        Expr["scipy_special_softmax axis _1"].monad(rows),
        scipy_special_softmax(rows, -1),
    )
    for finite in [-0., 0., max_finite, -max_finite]:
        _same(
            Expr["scipy_special_softmax axis 0"].monad(Noun(finite)),
            scipy_special_softmax(Noun(finite), 0),
        )
        _same(
            Expr["scipy_special_softmax axis _1"].monad(Noun(finite)),
            scipy_special_softmax(Noun(finite), -1),
        )
    var from_phrase = Expr["scipy_special_softmax axis 0"].monad(rows)
    from_phrase.float_values[0] = 42.
    assert_equal(rows.float_values[0], 0.)
    with assert_raises(contains="nonempty"):
        _ = Expr["scipy_special_softmax"].monad(empty)
    with assert_raises(contains="requires one argument"):
        _ = Expr["scipy_special_softmax"].dyad(rows, rows)

    assert_equal(Expr["scipy_special_log_softmax"].describe(), "scipy_special_log_softmax")
    assert_equal(
        Expr["scipy_special_log_softmax axis 0"].describe(), "scipy_special_log_softmax axis 0"
    )
    assert_equal(
        Expr["scipy_special_log_softmax axis _1"].describe(),
        "scipy_special_log_softmax axis _1",
    )
    _same(Expr["scipy_special_log_softmax"].monad(wide), scipy_special_log_softmax(wide))
    _same(Expr["scipy_special_log_softmax"].monad(rows), scipy_special_log_softmax(rows))
    _same(
        Expr["scipy_special_log_softmax axis 0"].monad(rows),
        scipy_special_log_softmax(rows, 0),
    )
    _same(
        Expr["scipy_special_log_softmax axis _1"].monad(rows),
        scipy_special_log_softmax(rows, -1),
    )
    for finite in [-0., 0., max_finite, -max_finite]:
        _same(
            Expr["scipy_special_log_softmax axis 0"].monad(Noun(finite)),
            scipy_special_log_softmax(Noun(finite), 0),
        )
        _same(
            Expr["scipy_special_log_softmax axis _1"].monad(Noun(finite)),
            scipy_special_log_softmax(Noun(finite), -1),
        )
    var from_log_phrase = Expr["scipy_special_log_softmax axis 0"].monad(rows)
    from_log_phrase.float_values[0] = 42.
    assert_equal(rows.float_values[0], 0.)
    with assert_raises(contains="nonempty"):
        _ = Expr["scipy_special_log_softmax"].monad(empty)
    with assert_raises(contains="requires one argument"):
        _ = Expr["scipy_special_log_softmax"].dyad(rows, rows)

    print("softmax and log_softmax replay passed")
