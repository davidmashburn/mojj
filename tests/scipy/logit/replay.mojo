"""Offline logit replay: independent 1280/1600-bit oracle and SciPy 1.18.0."""

from std.collections import List
from std.math import isfinite, isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true
from mojj import Expr, Logit, Noun, scipy_special_logit
from mojj.numpy_unary import UnaryRegistry


def check_value(got: Float64, expected: UInt64, max_steps: UInt64) raises:
    var bits = bitcast[DType.uint64](got)
    var want = bitcast[DType.float64](expected)
    if isnan(want):
        assert_true(isnan(got))
        assert_true((bits & 0x0008000000000000) != 0)  # Quiet, no payload promise.
    elif not isfinite(want) or want == 0.0:
        assert_equal(bits, expected)
    else:
        assert_true(isfinite(got) and got != 0.0)
        assert_equal(bits >> 63, expected >> 63)
        assert_true(max(bits, expected) - min(bits, expected) <= max_steps)


def check_point(x: UInt64, mathematical: UInt64, scipy: UInt64) raises:
    var value = bitcast[DType.float64](x)
    for got in [Logit.apply(value), scipy_special_logit(Noun(value)).as_float(),
                Expr["scipy.special.logit"].monad(Noun(value)).as_float()]:
        check_value(got, mathematical, 3)
        check_value(got, scipy, 4)


def same(actual: Noun, expected: Noun) raises:
    assert_equal(actual.dims(), expected.dims())
    assert_true(actual.is_float64())
    for i in range(expected.length()):
        check_value(actual.at(i).as_float(),
                    bitcast[DType.uint64](expected.at(i).as_float()), 0)


def check_shapes() raises:
    var lanes: List[Float64] = [0.0, 0.25, 0.5, 0.75, 1.0, -1.0]
    var outputs = List[Float64]()
    for x in lanes:
        outputs.append(Logit.apply(x))
    for dims in [List[Int]([6]), List[Int]([2, 3]), List[Int]([1, 2, 3])]:
        var values = Noun(lanes).with_shape(dims)
        var want = Noun(outputs).with_shape(dims)
        same(scipy_special_logit(values), want)
        same(Expr["scipy.special.logit"].monad(values), want)
        same(Expr["scipy.special.logit of numpy.positive"].monad(values), want)
        var owned = scipy_special_logit(values)
        owned.float_values[0] = 42.0
        assert_equal(values.float_values[0], 0.0)
    for dims in [List[Int]([0]), List[Int]([0, 3]), List[Int]([2, 0]), List[Int]([2, 0, 3])]:
        var empty = Noun(List[Float64]()).with_shape(dims)
        same(scipy_special_logit(empty), empty)
        same(Expr["scipy.special.logit"].monad(empty), empty)
        same(Expr["scipy.special.logit of numpy.positive"].monad(empty), empty)
    for value in [Noun(1), Noun(List[Int]([0, 1]))]:
        with assert_raises(contains="Float64"):
            _ = scipy_special_logit(value)
        with assert_raises(contains="Float64"):
            _ = Expr["scipy.special.logit"].monad(value)
    with assert_raises(contains="scipy_special_logit requires one argument"):
        _ = Expr["scipy.special.logit"].dyad(Noun(0.25), Noun(0.75))
    comptime assert Expr["scipy.special.logit axis 0"].ast.error != ""
    assert_equal(Logit.describe(), "logit")
    assert_equal(Expr["scipy.special.logit"].describe(), "scipy.special.logit")
    assert_equal(Expr["scipy.special.logit of numpy.positive"].describe(),
                 "compose_all(scipy.special.logit, numpy.positive)")
    # Prepared programs serialize indices; previous entries must stay fixed.
    comptime assert UnaryRegistry.index("numpy_expm1") == 0
    comptime assert UnaryRegistry.index("scipy_special_ndtr") == 13
    comptime assert UnaryRegistry.index("numpy_imag") == 45
    comptime assert UnaryRegistry.index("scipy_special_exprel") == 46
    comptime assert UnaryRegistry.index("scipy_special_softplus") == 47
    comptime assert UnaryRegistry.index("scipy_special_logit") == 48


def main() raises:
    check_shapes()
    # 0x0.0p+0
    check_point(0x0000000000000000, 0xfff0000000000000, 0xfff0000000000000)
    # 0x0.0000000000001p-1022
    check_point(0x0000000000000001, 0xc0874385446d71c3, 0xc0874385446d71c3)
    # 0x0.0000000000002p-1022
    check_point(0x0000000000000002, 0xc0873df9b3adb335, 0xc0873df9b3adb335)
    # 0x0.0000000000003p-1022
    check_point(0x0000000000000003, 0xc0873abb4f301b42, 0xc0873abb4f301b42)
    # 0x0.0000000000007p-1022
    check_point(0x0000000000000007, 0xc08733f40b165896, 0xc08733f40b165896)
    # 0x0.00000000000ffp-1022
    check_point(0x00000000000000ff, 0xc0871730c27229fc, 0xc0871730c27229fc)
    # 0x0.fffffffffffffp-1022
    check_point(0x000fffffffffffff, 0xc086232bdd7abcd2, 0xc086232bdd7abcd2)
    # 0x1.0000000000000p-1022
    check_point(0x0010000000000000, 0xc086232bdd7abcd2, 0xc086232bdd7abcd2)
    # 0x1.0000000000001p-1022
    check_point(0x0010000000000001, 0xc086232bdd7abcd2, 0xc086232bdd7abcd2)
    # 0x1.0000000000000p-1000
    check_point(0x0170000000000000, 0xc085a92d6d005c94, 0xc085a92d6d005c94)
    # 0x1.0000000000000p-100
    check_point(0x39b0000000000000, 0xc051542457337d43, 0xc051542457337d43)
    # 0x1.84212fdc05350p-54
    check_point(0x3c984212fdc05350, 0xc04281c3bba3c6e6, 0xc04281c3bba3c6e6)
    # 0x1.0000000000000p-53
    check_point(0x3ca0000000000000, 0xc0425e4f7b2737fa, 0xc0425e4f7b2737fa)
    # 0x1.0000000000000p-52
    check_point(0x3cb0000000000000, 0xc04205966f2b4f12, 0xc04205966f2b4f12)
    # 0x1.35e6a445f3000p-13
    check_point(0x3f235e6a445f3000, 0xc021a3ae72573147, 0xc021a3ae72573147)
    # 0x1.34d545f6e0000p-12
    check_point(0x3f334d545f6e0000, 0xc020427b715c1f3c, 0xc020427b715c1f3c)
    # 0x1.c618747102800p-12
    check_point(0x3f3c618747102800, 0xc01efa1051405e4b, 0xc01efa1051405e4b)
    # 0x1.235dd3a2b0400p-11
    check_point(0x3f4235dd3a2b0400, 0xc01dfa87c734b167, 0xc01dfa87c734b167)
    # 0x1.4d04ab3f6d400p-11
    check_point(0x3f44d04ab3f6d400, 0xc01d71a07ddd6527, 0xc01d71a07ddd6527)
    # 0x1.4fc29643cec00p-11
    check_point(0x3f44fc29643cec00, 0xc01d69399fc69acc, 0xc01d69399fc69acb)
    # 0x1.703393ae2b400p-11
    check_point(0x3f4703393ae2b400, 0xc01d0ab6fa349e4b, 0xc01d0ab6fa349e4b)
    # 0x1.a4d41f91b5c00p-11
    check_point(0x3f4a4d41f91b5c00, 0xc01c81cf6b178fc7, 0xc01c81cf6b178fc7)
    # 0x1.cb0a4111aec00p-11
    check_point(0x3f4cb0a4111aec00, 0xc01c28bce19a63c6, 0xc01c28bce19a63c6)
    # 0x1.0000000000000p-10
    check_point(0x3f50000000000000, 0xc01bb8d39eb37215, 0xc01bb8d39eb37215)
    # 0x1.3c8649e0a0600p-10
    check_point(0x3f53c8649e0a0600, 0xc01adf45efa7450f, 0xc01adf45efa7450f)
    # 0x1.3d6ad03c02400p-10
    check_point(0x3f53d6ad03c02400, 0xc01adc62c6280812, 0xc01adc62c6280812)
    # 0x1.f13285fc44c90p-4
    check_point(0x3fbf13285fc44c90, 0xbfffab7f4683dbb1, 0xbfffab7f4683dbb0)
    # 0x1.0000000000000p-3
    check_point(0x3fc0000000000000, 0xbfff2272ae325a57, 0xbfff2272ae325a58)
    # 0x1.fffffffffffffp-3
    check_point(0x3fcfffffffffffff, 0xbff193ea7aad030b, 0xbff193ea7aad030b)
    # 0x1.0000000000000p-2
    check_point(0x3fd0000000000000, 0xbff193ea7aad030b, 0xbff193ea7aad030b)
    # 0x1.0000000000001p-2
    check_point(0x3fd0000000000001, 0xbff193ea7aad0309, 0xbff193ea7aad0309)
    # 0x1.33333333332b9p-2
    check_point(0x3fd33333333332b9, 0xbfeb1d10670aafbc, 0xbfeb1d10670aafbe)
    # 0x1.3333333333332p-2
    check_point(0x3fd3333333333332, 0xbfeb1d10670aae9c, 0xbfeb1d10670aae9c)
    # 0x1.3333333333333p-2
    check_point(0x3fd3333333333333, 0xbfeb1d10670aae9a, 0xbfeb1d10670aae9a)
    # 0x1.3333333333334p-2
    check_point(0x3fd3333333333334, 0xbfeb1d10670aae98, 0xbfeb1d10670aae98)
    # 0x1.ffff800000001p-2
    check_point(0x3fdffff800000001, 0xbedffffffffcaaab, 0xbedffffffffcaaab)
    # 0x1.fffffffffffffp-2
    check_point(0x3fdfffffffffffff, 0xbcb0000000000000, 0xbcb0000000000000)
    # 0x1.0000000000000p-1
    check_point(0x3fe0000000000000, 0x0000000000000000, 0x0000000000000000)
    # 0x1.0000000000001p-1
    check_point(0x3fe0000000000001, 0x3cc0000000000000, 0x3cc0000000000000)
    # 0x1.4ccccccccccccp-1
    check_point(0x3fe4cccccccccccc, 0x3fe3cf2b50617c92, 0x3fe3cf2b50617c92)
    # 0x1.4cccccccccccdp-1
    check_point(0x3fe4cccccccccccd, 0x3fe3cf2b50617c96, 0x3fe3cf2b50617c96)
    # 0x1.4cccccccccccep-1
    check_point(0x3fe4ccccccccccce, 0x3fe3cf2b50617c9b, 0x3fe3cf2b50617c9b)
    # 0x1.7ffffffffffffp-1
    check_point(0x3fe7ffffffffffff, 0x3ff193ea7aad0308, 0x3ff193ea7aad0308)
    # 0x1.8000000000000p-1
    check_point(0x3fe8000000000000, 0x3ff193ea7aad030b, 0x3ff193ea7aad030b)
    # 0x1.8000000000001p-1
    check_point(0x3fe8000000000001, 0x3ff193ea7aad030d, 0x3ff193ea7aad030d)
    # 0x1.c000000000000p-1
    check_point(0x3fec000000000000, 0x3fff2272ae325a57, 0x3fff2272ae325a57)
    # 0x1.ff80000000000p-1
    check_point(0x3feff80000000000, 0x401bb8d39eb37215, 0x401bb8d39eb37215)
    # 0x1.fffffffffe000p-1
    check_point(0x3fefffffffffe000, 0x403bb9d3beb8c76b, 0x403bb9d3beb8c76b)
    # 0x1.ffffffffffffep-1
    check_point(0x3feffffffffffffe, 0x404205966f2b4f12, 0x404205966f2b4f12)
    # 0x1.fffffffffffffp-1
    check_point(0x3fefffffffffffff, 0x40425e4f7b2737fa, 0x40425e4f7b2737fa)
    # 0x1.0000000000000p+0
    check_point(0x3ff0000000000000, 0x7ff0000000000000, 0x7ff0000000000000)
    # 0x1.0000000000001p+0
    check_point(0x3ff0000000000001, 0x7ff8000000000000, 0x7ff8000000000000)
    # 0x1.fffffffffffffp+1023
    check_point(0x7fefffffffffffff, 0x7ff8000000000000, 0x7ff8000000000000)
    # inf
    check_point(0x7ff0000000000000, 0x7ff8000000000000, 0x7ff8000000000000)
    # nan
    check_point(0x7ff0000000000001, 0x7ff8000000000000, 0x7ff8000000000001)
    # nan
    check_point(0x7ff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000)
    # nan
    check_point(0x7ff8000000000123, 0x7ff8000000000000, 0x7ff8000000000123)
    # -0x0.0p+0
    check_point(0x8000000000000000, 0xfff0000000000000, 0xfff0000000000000)
    # -0x0.0000000000001p-1022
    check_point(0x8000000000000001, 0x7ff8000000000000, 0x7ff8000000000000)
    # -0x1.0000000000000p+0
    check_point(0xbff0000000000000, 0x7ff8000000000000, 0x7ff8000000000000)
    # -0x1.fffffffffffffp+1023
    check_point(0xffefffffffffffff, 0x7ff8000000000000, 0x7ff8000000000000)
    # -inf
    check_point(0xfff0000000000000, 0x7ff8000000000000, 0x7ff8000000000000)
    # nan
    check_point(0xfff0000000000001, 0x7ff8000000000000, 0xfff8000000000001)
    # nan
    check_point(0xfff8000000000000, 0x7ff8000000000000, 0xfff8000000000000)
    print("Float64 logit replay passed: 64 frozen lanes and mapping contracts")
