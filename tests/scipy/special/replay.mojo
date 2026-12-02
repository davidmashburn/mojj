"""Offline binary64 regressions against 100-digit references and SciPy cutoffs."""

from std.collections import List
from std.math import isfinite, isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true
from mojj.core import ScalarOp
from mojj.nouns import Noun
from mojj.scipy_special import (
    Erf, Erfc, LogExpit, Ndtr, scipy_special_erf, scipy_special_erfc,
    scipy_special_log_expit, scipy_special_ndtr,
)


def check_bits(actual: Float64, expected: UInt64, max_ulps: UInt64) raises:
    var want = bitcast[DType.float64](expected)
    var bits = bitcast[DType.uint64](actual)
    if isnan(want):
        assert_true(isnan(actual))
    elif want == 0. or not isfinite(want):
        assert_equal(bits, expected)
    else:
        assert_true(isfinite(actual) and actual != 0. and (actual < 0.) == (want < 0.))
        assert_true(max(expected, bits) - min(expected, bits) <= max_ulps)


def check_point(x: UInt64, log_expit: UInt64, erf: UInt64, erfc: UInt64, ndtr: UInt64) raises:
    var value = bitcast[DType.float64](x)
    check_bits(LogExpit.apply(value), log_expit, 2)
    check_bits(Erf.apply(value), erf, 8)
    check_bits(Erfc.apply(value), erfc, 8)
    check_bits(Ndtr.apply(value), ndtr, 8)


def check_shape[Op: ScalarOp, typed: def(Noun) raises thin -> Noun]() raises:
    var values: List[Float64] = [-37.5, -0., 0., 1., 26.7, 710.]
    var matrix = Noun(values).with_shape([2, 3])
    var result = typed(matrix)
    assert_equal(result.dims(), [2, 3])
    for i in range(len(values)):
        var want = bitcast[DType.uint64](Op.apply(values[i]))
        assert_equal(bitcast[DType.uint64](result.float_values[i]), want)
        assert_equal(bitcast[DType.uint64](typed(Noun(values[i])).as_float()), want)
    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    assert_equal(typed(empty).dims(), [2, 0, 3])
    with assert_raises(contains="Float64"):
        _ = typed(Noun(1))


def main() raises:
    check_shape[LogExpit, scipy_special_log_expit]()
    check_shape[Erf, scipy_special_erf]()
    check_shape[Erfc, scipy_special_erfc]()
    check_shape[Ndtr, scipy_special_ndtr]()
    # x = -0.0
    check_point(0x8000000000000000, 0xbfe62e42fefa39ef, 0x8000000000000000, 0x3ff0000000000000, 0x3fe0000000000000)
    # x = 0.0
    check_point(0x0000000000000000, 0xbfe62e42fefa39ef, 0x0000000000000000, 0x3ff0000000000000, 0x3fe0000000000000)
    # x = -5e-324
    check_point(0x8000000000000001, 0xbfe62e42fefa39ef, 0x8000000000000001, 0x3ff0000000000000, 0x3fe0000000000000)
    # x = 5e-324
    check_point(0x0000000000000001, 0xbfe62e42fefa39ef, 0x0000000000000001, 0x3ff0000000000000, 0x3fe0000000000000)
    # x = -1.0
    check_point(0xbff0000000000000, 0xbff5031eafefb049, 0xbfeaf767a741088b, 0x3ffd7bb3d3a08445, 0x3fc44ed0bb7cb20b)
    # x = 1.0
    check_point(0x3ff0000000000000, 0xbfd40c7abfbec124, 0x3feaf767a741088b, 0x3fc4226162fbddd5, 0x3feaec4bd120d37d)
    # x = -37.5
    check_point(0xc042c00000000000, 0xc042c00000000000, 0xbff0000000000000, 0x4000000000000000, 0x00208eda98086fd1)
    # x = -37.67712072049518
    check_point(0xc042d6abe44afc42, 0xc042d6abe44afc42, 0xbff0000000000000, 0x4000000000000000, 0x00000ad5bf4b2a63)
    # x = -37.67712072049519
    check_point(0xc042d6abe44afc43, 0xc042d6abe44afc43, 0xbff0000000000000, 0x4000000000000000, 0x0000000000000000)
    # x = 26.641747557046326
    check_point(0x403aa4499161cd47, 0xbd87a7b876ab7d77, 0x3ff0000000000000, 0x000015ab7e9654c1, 0x3ff0000000000000)
    # x = 26.64174755704633
    check_point(0x403aa4499161cd48, 0xbd87a7b876ab7d5f, 0x3ff0000000000000, 0x0000000000000000, 0x3ff0000000000000)
    # x = -1000.0
    check_point(0xc08f400000000000, 0xc08f400000000000, 0xbff0000000000000, 0x4000000000000000, 0x0000000000000000)
    # x = 710.0
    check_point(0x4086300000000000, 0x80033802fd28b3c3, 0x3ff0000000000000, 0x0000000000000000, 0x3ff0000000000000)
    # x = 745.0
    check_point(0x4087480000000000, 0x8000000000000001, 0x3ff0000000000000, 0x0000000000000000, 0x3ff0000000000000)
    # x = inf
    check_point(0x7ff0000000000000, 0x8000000000000000, 0x3ff0000000000000, 0x0000000000000000, 0x3ff0000000000000)
    # x = -inf
    check_point(0xfff0000000000000, 0xfff0000000000000, 0xbff0000000000000, 0x4000000000000000, 0x0000000000000000)
    # x = nan
    check_point(0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000)
