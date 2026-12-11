"""Offline i1e replay: frozen high-precision oracle and SciPy 1.18.0."""

from std.collections import List
from std.math import isfinite, isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true
from mojj import Expr, I1e, Noun, scipy_special_i1e
from mojj.numpy_unary import UnaryRegistry
from mojj._i1e import _I1E_A, _I1E_B


def check_value(got: Float64, expected: UInt64, max_steps: UInt64) raises:
    var bits = bitcast[DType.uint64](got)
    var want = bitcast[DType.float64](expected)
    if isnan(want):
        assert_true(isnan(got))
        assert_true((bits & 0x0008000000000000) != 0)
    else:
        assert_true(isfinite(got))
        assert_equal(bits >> 63, expected >> 63)
        assert_true(max(bits, expected) - min(bits, expected) <= max_steps)
        var sub = bitcast[DType.float64](UInt64(1))
        assert_true(abs(got - want) <= 2.0e-15 * abs(want) + sub)


def check_point(x: UInt64, mathematical: UInt64, scipy: UInt64) raises:
    var value = bitcast[DType.float64](x)
    for got in [I1e.apply(value), scipy_special_i1e(Noun(value)).as_float(),
                Expr["scipy.special.i1e"].monad(Noun(value)).as_float()]:
        if value == 0.0 or (x & 0x7fffffffffffffff) == 0x7ff0000000000000:
            var want = UInt64(0x8000000000000000) if value < 0.0 else UInt64(0)
            assert_equal(bitcast[DType.uint64](got), want)
        check_value(got, mathematical, 8)
        check_value(got, scipy, 8)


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
        outputs.append(I1e.apply(x))
    for dims in [List[Int]([6]), List[Int]([2, 3]), List[Int]([1, 2, 3])]:
        var values = Noun(lanes).with_shape(dims)
        var want = Noun(outputs).with_shape(dims)
        same(scipy_special_i1e(values), want)
        same(Expr["scipy.special.i1e"].monad(values), want)
        same(Expr["scipy.special.i1e of numpy.positive"].monad(values), want)
        var owned = scipy_special_i1e(values)
        owned.float_values[0] = 42.0
        assert_equal(values.float_values[0], 0.0)
    for dims in [List[Int]([0]), List[Int]([0, 3]), List[Int]([2, 0]), List[Int]([2, 0, 3])]:
        var empty = Noun(List[Float64]()).with_shape(dims)
        same(scipy_special_i1e(empty), empty)
        same(Expr["scipy.special.i1e"].monad(empty), empty)
        same(Expr["scipy.special.i1e of numpy.positive"].monad(empty), empty)
    for value in [Noun(1), Noun(List[Int]([0, 1]))]:
        with assert_raises(contains="Float64"):
            _ = scipy_special_i1e(value)
        with assert_raises(contains="Float64"):
            _ = Expr["scipy.special.i1e"].monad(value)
    with assert_raises(contains="scipy_special_i1e requires one argument"):
        _ = Expr["scipy.special.i1e"].dyad(Noun(0.25), Noun(0.75))
    comptime assert Expr["scipy.special.i1e axis 0"].ast.error != ""
    assert_equal(I1e.describe(), "i1e")
    assert_equal(Expr["scipy.special.i1e"].describe(), "scipy.special.i1e")
    assert_equal(Expr["scipy.special.i1e of numpy.positive"].describe(),
                 "compose_all(scipy.special.i1e, numpy.positive)")


def check_registry() raises:
    comptime assert UnaryRegistry.index("numpy_expm1") == 0
    comptime assert UnaryRegistry.index("numpy_log1p") == 1
    comptime assert UnaryRegistry.index("numpy_exp") == 2
    comptime assert UnaryRegistry.index("numpy_log") == 3
    comptime assert UnaryRegistry.index("numpy_sqrt") == 4
    comptime assert UnaryRegistry.index("numpy_absolute") == 5
    comptime assert UnaryRegistry.index("numpy_sin") == 6
    comptime assert UnaryRegistry.index("numpy_cos") == 7
    comptime assert UnaryRegistry.index("numpy_tanh") == 8
    comptime assert UnaryRegistry.index("scipy_special_expit") == 9
    comptime assert UnaryRegistry.index("scipy_special_erf") == 10
    comptime assert UnaryRegistry.index("scipy_special_erfc") == 11
    comptime assert UnaryRegistry.index("scipy_special_log_expit") == 12
    comptime assert UnaryRegistry.index("scipy_special_ndtr") == 13
    comptime assert UnaryRegistry.index("scipy_special_entr") == 14
    comptime assert UnaryRegistry.index("numpy_sign") == 15
    comptime assert UnaryRegistry.index("numpy_floor") == 16
    comptime assert UnaryRegistry.index("numpy_ceil") == 17
    comptime assert UnaryRegistry.index("numpy_trunc") == 18
    comptime assert UnaryRegistry.index("numpy_rint") == 19
    comptime assert UnaryRegistry.index("numpy_cbrt") == 20
    comptime assert UnaryRegistry.index("numpy_log2") == 21
    comptime assert UnaryRegistry.index("numpy_log10") == 22
    comptime assert UnaryRegistry.index("numpy_exp2") == 23
    comptime assert UnaryRegistry.index("numpy_square") == 24
    comptime assert UnaryRegistry.index("numpy_reciprocal") == 25
    comptime assert UnaryRegistry.index("numpy_negative") == 26
    comptime assert UnaryRegistry.index("numpy_positive") == 27
    comptime assert UnaryRegistry.index("numpy_sinh") == 28
    comptime assert UnaryRegistry.index("numpy_cosh") == 29
    comptime assert UnaryRegistry.index("numpy_asinh") == 30
    comptime assert UnaryRegistry.index("numpy_atanh") == 31
    comptime assert UnaryRegistry.index("numpy_acosh") == 32
    comptime assert UnaryRegistry.index("numpy_arctan") == 33
    comptime assert UnaryRegistry.index("numpy_arcsin") == 34
    comptime assert UnaryRegistry.index("numpy_arccos") == 35
    comptime assert UnaryRegistry.index("numpy_tan") == 36
    comptime assert UnaryRegistry.index("numpy_deg2rad") == 37
    comptime assert UnaryRegistry.index("numpy_rad2deg") == 38
    comptime assert UnaryRegistry.index("numpy_sinc") == 39
    comptime assert UnaryRegistry.index("numpy_spacing") == 40
    comptime assert UnaryRegistry.index("numpy_nan_to_num") == 41
    comptime assert UnaryRegistry.index("numpy_angle") == 42
    comptime assert UnaryRegistry.index("numpy_conjugate") == 43
    comptime assert UnaryRegistry.index("numpy_real") == 44
    comptime assert UnaryRegistry.index("numpy_imag") == 45
    comptime assert UnaryRegistry.index("scipy_special_exprel") == 46
    comptime assert UnaryRegistry.index("scipy_special_softplus") == 47
    comptime assert UnaryRegistry.index("scipy_special_logit") == 48
    comptime assert UnaryRegistry.index("scipy_special_i0e") == 49
    comptime assert UnaryRegistry.index("scipy_special_i1e") == 50


def check_coefficients() raises:
    assert_equal(bitcast[DType.uint64](_I1E_A[0]), UInt64(0x3c499f2a0c3c4014))
    assert_equal(bitcast[DType.uint64](_I1E_A[1]), UInt64(0xbc7857d0c38a0576))
    assert_equal(bitcast[DType.uint64](_I1E_A[2]), UInt64(0x3ca663e3e593bfac))
    assert_equal(bitcast[DType.uint64](_I1E_A[3]), UInt64(0xbcd3eaaa7e0d1573))
    assert_equal(bitcast[DType.uint64](_I1E_A[4]), UInt64(0x3d011d7f0615290c))
    assert_equal(bitcast[DType.uint64](_I1E_A[5]), UInt64(0xbd2c628e1c8f0b3b))
    assert_equal(bitcast[DType.uint64](_I1E_A[6]), UInt64(0x3d56af784779d955))
    assert_equal(bitcast[DType.uint64](_I1E_A[7]), UInt64(0xbd8173835fb70366))
    assert_equal(bitcast[DType.uint64](_I1E_A[8]), UInt64(0x3da9cee2b21d3154))
    assert_equal(bitcast[DType.uint64](_I1E_A[9]), UInt64(0xbdd2510397eb07de))
    assert_equal(bitcast[DType.uint64](_I1E_A[10]), UInt64(0x3df8ea34b43fdf6c))
    assert_equal(bitcast[DType.uint64](_I1E_A[11]), UInt64(0xbe20361b28ea67e6))
    assert_equal(bitcast[DType.uint64](_I1E_A[12]), UInt64(0x3e44258e02395010))
    assert_equal(bitcast[DType.uint64](_I1E_A[13]), UInt64(0xbe67dd3e24b8c3e8))
    assert_equal(bitcast[DType.uint64](_I1E_A[14]), UInt64(0x3e8ae344b347d108))
    assert_equal(bitcast[DType.uint64](_I1E_A[15]), UInt64(0xbeacc0798363992a))
    assert_equal(bitcast[DType.uint64](_I1E_A[16]), UInt64(0x3ecd1c4ed511afc5))
    assert_equal(bitcast[DType.uint64](_I1E_A[17]), UInt64(0xbeebd5f9b8debbcf))
    assert_equal(bitcast[DType.uint64](_I1E_A[18]), UInt64(0x3f0911b542c70d0b))
    assert_equal(bitcast[DType.uint64](_I1E_A[19]), UInt64(0xbf2533cad3d694fe))
    assert_equal(bitcast[DType.uint64](_I1E_A[20]), UInt64(0x3f40c95db6c6df7d))
    assert_equal(bitcast[DType.uint64](_I1E_A[21]), UInt64(0xbf58cc620b3cd4a4))
    assert_equal(bitcast[DType.uint64](_I1E_A[22]), UInt64(0x3f71065349d3a1b4))
    assert_equal(bitcast[DType.uint64](_I1E_A[23]), UInt64(0xbf85a29f7913a26a))
    assert_equal(bitcast[DType.uint64](_I1E_A[24]), UInt64(0x3f9951e3e7bb2349))
    assert_equal(bitcast[DType.uint64](_I1E_A[25]), UInt64(0xbfab1bbc537c9ebc))
    assert_equal(bitcast[DType.uint64](_I1E_A[26]), UInt64(0x3fba46dad536f53c))
    assert_equal(bitcast[DType.uint64](_I1E_A[27]), UInt64(0xbfc694d10469192e))
    assert_equal(bitcast[DType.uint64](_I1E_A[28]), UInt64(0x3fd02a63724a7ffa))
    assert_equal(bitcast[DType.uint64](_I1E_B[0]), UInt64(0x3c61556db352e8e6))
    assert_equal(bitcast[DType.uint64](_I1E_B[1]), UInt64(0x3c545b8aea87b950))
    assert_equal(bitcast[DType.uint64](_I1E_B[2]), UInt64(0xbc8acea3b2532277))
    assert_equal(bitcast[DType.uint64](_I1E_B[3]), UInt64(0xbc82806c9c773320))
    assert_equal(bitcast[DType.uint64](_I1E_B[4]), UInt64(0x3cb55915fceb588a))
    assert_equal(bitcast[DType.uint64](_I1E_B[5]), UInt64(0x3cb7d68e5f04a2d1))
    assert_equal(bitcast[DType.uint64](_I1E_B[6]), UInt64(0xbce0efcd8bc4d22a))
    assert_equal(bitcast[DType.uint64](_I1E_B[7]), UInt64(0xbcf12db5138afbc7))
    assert_equal(bitcast[DType.uint64](_I1E_B[8]), UInt64(0x3d0776e1762d31e8))
    assert_equal(bitcast[DType.uint64](_I1E_B[9]), UInt64(0x3d280d3c26b3281e))
    assert_equal(bitcast[DType.uint64](_I1E_B[10]), UInt64(0xbd17a9482e6d22a0))
    assert_equal(bitcast[DType.uint64](_I1E_B[11]), UInt64(0xbd5cbc458e73e255))
    assert_equal(bitcast[DType.uint64](_I1E_B[12]), UInt64(0xbd6953e1076ab493))
    assert_equal(bitcast[DType.uint64](_I1E_B[13]), UInt64(0x3d81e7d3f6439fa3))
    assert_equal(bitcast[DType.uint64](_I1E_B[14]), UInt64(0x3daf101f653c457b))
    assert_equal(bitcast[DType.uint64](_I1E_B[15]), UInt64(0x3dc1e1a1f1587865))
    assert_equal(bitcast[DType.uint64](_I1E_B[16]), UInt64(0xbdb4dcf9d4504c0c))
    assert_equal(bitcast[DType.uint64](_I1E_B[17]), UInt64(0xbe0334ca5423dd80))
    assert_equal(bitcast[DType.uint64](_I1E_B[18]), UInt64(0xbe30790b9ad53528))
    assert_equal(bitcast[DType.uint64](_I1E_B[19]), UInt64(0xbe5c415394bb46c1))
    assert_equal(bitcast[DType.uint64](_I1E_B[20]), UInt64(0xbe90dbfd2e9e5443))
    assert_equal(bitcast[DType.uint64](_I1E_B[21]), UInt64(0xbed048df49ca0373))
    assert_equal(bitcast[DType.uint64](_I1E_B[22]), UInt64(0xbf1cfd7f804aa9a6))
    assert_equal(bitcast[DType.uint64](_I1E_B[23]), UInt64(0xbf83fda053fcdb4c))
    assert_equal(bitcast[DType.uint64](_I1E_B[24]), UInt64(0x3fe8ea18b55b1514))


def main() raises:
    check_registry()
    check_coefficients()
    check_shapes()
    check_point(0x0000000000000000, 0x0000000000000000, 0x0000000000000000)
    check_point(0x0000000000000001, 0x0000000000000000, 0x0000000000000001)
    check_point(0x0000000000000002, 0x0000000000000001, 0x0000000000000001)
    check_point(0x0000000000000003, 0x0000000000000001, 0x0000000000000002)
    check_point(0x0000000000000004, 0x0000000000000002, 0x0000000000000002)
    check_point(0x0000000000000005, 0x0000000000000002, 0x0000000000000003)
    check_point(0x0000000000000006, 0x0000000000000003, 0x0000000000000003)
    check_point(0x0000000000000007, 0x0000000000000003, 0x0000000000000004)
    check_point(0x0000000000000008, 0x0000000000000004, 0x0000000000000004)
    check_point(0x0000000000000009, 0x0000000000000004, 0x0000000000000005)
    check_point(0x000000000000000a, 0x0000000000000005, 0x0000000000000005)
    check_point(0x000000000000000b, 0x0000000000000005, 0x0000000000000006)
    check_point(0x000fffffffffffff, 0x0007ffffffffffff, 0x0008000000000000)
    check_point(0x0010000000000000, 0x0008000000000000, 0x0008000000000000)
    check_point(0x0010000000000001, 0x0008000000000000, 0x0008000000000001)
    check_point(0x001ffffffffffffe, 0x000fffffffffffff, 0x0010000000000000)
    check_point(0x001fffffffffffff, 0x000fffffffffffff, 0x0010000000000000)
    check_point(0x0020000000000000, 0x0010000000000000, 0x0010000000000001)
    check_point(0x401c000000000000, 0x3fc236889cd346ad, 0x3fc236889cd346aa)
    check_point(0x401ed22000000000, 0x3fc1759b56789b05, 0x3fc1759b56789afe)
    check_point(0x401fa86000000000, 0x3fc140b2ceccb980, 0x3fc140b2ceccb979)
    check_point(0x401fffffffffffec, 0x3fc12b94cad917cb, 0x3fc12b94cad917c8)
    check_point(0x401ffffffffffffe, 0x3fc12b94cad917c7, 0x3fc12b94cad917c6)
    check_point(0x401fffffffffffff, 0x3fc12b94cad917c6, 0x3fc12b94cad917c6)
    check_point(0x4020000000000000, 0x3fc12b94cad917c6, 0x3fc12b94cad917c4)
    check_point(0x4020000000000001, 0x3fc12b94cad917c6, 0x3fc12b94cad917c6)
    check_point(0x4020000000000002, 0x3fc12b94cad917c5, 0x3fc12b94cad917c5)
    check_point(0x4086300000000000, 0x3f8ea582f55bf479, 0x3f8ea582f55bf479)
    check_point(0x408f400000000000, 0x3f89d3c26834858b, 0x3f89d3c26834858c)
    check_point(0x4090000000000000, 0x3f8985e03d6d5c16, 0x3f8985e03d6d5c15)
    check_point(0x7fe1ccf385ebc8a0, 0x1fe11dda54905d54, 0x1fe11dda54905d54)
    check_point(0x7fefffffffffffff, 0x1fd9884533d43651, 0x1fd9884533d43652)
    check_point(0x7ff0000000000000, 0x0000000000000000, 0x0000000000000000)
    check_point(0x7ff8000000000000, 0x7ff8000000000000, 0xfff8000000000000)
    check_point(0x8000000000000000, 0x0000000000000000, 0x0000000000000000)
    check_point(0x8000000000000001, 0x8000000000000000, 0x8000000000000001)
    check_point(0x8000000000000002, 0x8000000000000001, 0x8000000000000001)
    check_point(0x8000000000000003, 0x8000000000000001, 0x8000000000000002)
    check_point(0x8000000000000004, 0x8000000000000002, 0x8000000000000002)
    check_point(0x8000000000000005, 0x8000000000000002, 0x8000000000000003)
    check_point(0x8000000000000006, 0x8000000000000003, 0x8000000000000003)
    check_point(0x8000000000000007, 0x8000000000000003, 0x8000000000000004)
    check_point(0x8000000000000008, 0x8000000000000004, 0x8000000000000004)
    check_point(0x8000000000000009, 0x8000000000000004, 0x8000000000000005)
    check_point(0x800000000000000a, 0x8000000000000005, 0x8000000000000005)
    check_point(0x800fffffffffffff, 0x8007ffffffffffff, 0x8008000000000000)
    check_point(0x8010000000000000, 0x8008000000000000, 0x8008000000000000)
    check_point(0x8010000000000001, 0x8008000000000000, 0x8008000000000001)
    check_point(0x801fffffffffffff, 0x800fffffffffffff, 0x8010000000000000)
    check_point(0x8020000000000000, 0x8010000000000000, 0x8010000000000001)
    check_point(0xc01c000000000000, 0xbfc236889cd346ad, 0xbfc236889cd346aa)
    check_point(0xc01fffffffffffec, 0xbfc12b94cad917cb, 0xbfc12b94cad917c8)
    check_point(0xc01ffffffffffffe, 0xbfc12b94cad917c7, 0xbfc12b94cad917c6)
    check_point(0xc01fffffffffffff, 0xbfc12b94cad917c6, 0xbfc12b94cad917c6)
    check_point(0xc020000000000000, 0xbfc12b94cad917c6, 0xbfc12b94cad917c4)
    check_point(0xc020000000000001, 0xbfc12b94cad917c6, 0xbfc12b94cad917c6)
    check_point(0xc020000000000002, 0xbfc12b94cad917c5, 0xbfc12b94cad917c5)
    check_point(0xc086300000000000, 0xbf8ea582f55bf479, 0xbf8ea582f55bf479)
    check_point(0xc08f400000000000, 0xbf89d3c26834858b, 0xbf89d3c26834858c)
    check_point(0xc090000000000000, 0xbf8985e03d6d5c16, 0xbf8985e03d6d5c15)
    check_point(0xffe1ccf385ebc8a0, 0x9fe11dda54905d54, 0x9fe11dda54905d54)
    check_point(0xffefffffffffffff, 0x9fd9884533d43651, 0x9fd9884533d43652)
    check_point(0xfff0000000000000, 0x8000000000000000, 0x8000000000000000)
    check_point(0xfff8000000000000, 0x7ff8000000000000, 0xfff8000000000000)
