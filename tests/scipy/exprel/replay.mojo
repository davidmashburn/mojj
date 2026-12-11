"""Offline binary64 exprel replay from SciPy 1.18.0 and 160-dp mpmath.

149 lanes from the corrected exprel oracle. Zero tolerance pins special bits
and SciPy's tiny-unity/overflow policy; other finite lanes allow 2 ULP vs mpmath.
"""

from std.collections import List
from std.math import isfinite
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true
from mojj import Exprel, Expr, Noun, scipy_special_exprel
from mojj.numpy_unary import UnaryRegistry


def check_point(x: UInt64, expected: UInt64, max_ulps: UInt64) raises:
    var value = bitcast[DType.float64](x)
    var got = Exprel.apply(value)
    var bits = bitcast[DType.uint64](got)
    if max_ulps == 0:
        assert_equal(bits, expected)
    else:
        assert_true(isfinite(got) and got > 0.)
        assert_true(max(bits, expected) - min(bits, expected) <= max_ulps)
    assert_equal(bitcast[DType.uint64](scipy_special_exprel(Noun(value)).as_float()), bits)
    assert_equal(bitcast[DType.uint64](Expr["scipy.special.exprel"].monad(Noun(value)).as_float()), bits)


def same(actual: Noun, expected: Noun) raises:
    assert_equal(actual.dims(), expected.dims())
    assert_true(actual.is_float64())
    for i in range(expected.length()):
        assert_equal(bitcast[DType.uint64](actual.at(i).as_float()),
                     bitcast[DType.uint64](expected.at(i).as_float()))


def check_shapes() raises:
    var lanes: List[Float64] = [-0., 0., -1., 1., -5e-324, 5e-324]
    for dims in [List[Int]([6]), List[Int]([2, 3]), List[Int]([1, 2, 3])]:
        var values = Noun(lanes).with_shape(dims)
        var expected = List[Float64]()
        for x in lanes:
            expected.append(Exprel.apply(x))
        var want = Noun(expected).with_shape(dims)
        same(scipy_special_exprel(values), want)
        same(Expr["scipy.special.exprel"].monad(values), want)
        same(Expr["scipy.special.exprel of numpy.positive"].monad(values), want)
        var owned = scipy_special_exprel(values)
        owned.float_values[0] = 42.
        assert_equal(bitcast[DType.uint64](values.float_values[0]), UInt64(0x8000000000000000))
    for dims in [List[Int]([0]), List[Int]([0, 3]), List[Int]([2, 0]), List[Int]([2, 0, 3])]:
        var empty = Noun(List[Float64]()).with_shape(dims)
        same(scipy_special_exprel(empty), empty)
        same(Expr["scipy.special.exprel"].monad(empty), empty)
        same(Expr["scipy.special.exprel of numpy.positive"].monad(empty), empty)
    for value in [Noun(1), Noun(List[Int]([1, 2]))]:
        with assert_raises(contains="Float64"):
            _ = scipy_special_exprel(value)
        with assert_raises(contains="Float64"):
            _ = Expr["scipy.special.exprel"].monad(value)
    with assert_raises(contains="scipy_special_exprel requires one argument"):
        _ = Expr["scipy.special.exprel"].dyad(Noun(1.), Noun(2.))
    comptime assert Expr["scipy.special.exprel axis 0"].ast.error != ""
    assert_equal(Exprel.describe(), "exprel")
    assert_equal(Expr["scipy.special.exprel"].describe(), "scipy.special.exprel")
    # Prepared programs serialize these indices; exprel is appended at 46.
    comptime assert UnaryRegistry.index("numpy_expm1") == 0
    comptime assert UnaryRegistry.index("scipy_special_ndtr") == 13
    comptime assert UnaryRegistry.index("numpy_imag") == 45
    comptime assert UnaryRegistry.index("scipy_special_exprel") == 46


def main() raises:
    check_shapes()

    # tiny_near_one
    check_point(0x3a00000000000000, 0x3ff0000000000000, 0)
    # tiny_near_one
    check_point(0xba00000000000000, 0x3ff0000000000000, 0)
    # pos_zero
    check_point(0x0000000000000000, 0x3ff0000000000000, 0)
    # neg_zero
    check_point(0x8000000000000000, 0x3ff0000000000000, 0)
    # nan
    check_point(0x7ff8000000000000, 0x7ff8000000000000, 0)
    # pos_inf
    check_point(0x7ff0000000000000, 0x7ff0000000000000, 0)
    # neg_inf
    check_point(0xfff0000000000000, 0x0000000000000000, 0)
    # nan
    check_point(0x7ff8000000000001, 0x7ff8000000000001, 0)
    # nan
    check_point(0xfff8000000000001, 0xfff8000000000001, 0)
    # tiny_near_one
    check_point(0x0010000000000000, 0x3ff0000000000000, 0)
    # tiny_near_one
    check_point(0x8010000000000000, 0x3ff0000000000000, 0)
    # tiny_near_one
    check_point(0x0000000000000001, 0x3ff0000000000000, 0)
    # tiny_near_one
    check_point(0x8000000000000001, 0x3ff0000000000000, 0)
    # small_series
    check_point(0x3cb0000000000000, 0x3ff0000000000001, 2)
    # small_series
    check_point(0xbcb0000000000000, 0x3fefffffffffffff, 2)
    # small_series
    check_point(0x3cb0000000000001, 0x3ff0000000000001, 2)
    # small_series
    check_point(0xbcb0000000000001, 0x3fefffffffffffff, 2)
    # ordinary_finite
    check_point(0xbff0000000000000, 0x3fe43a54e4e98864, 2)
    # ordinary_finite
    check_point(0x3ff0000000000000, 0x3ffb7e151628aed3, 2)
    # ordinary_finite
    check_point(0xc000000000000000, 0x3fdbab5557101f8d, 2)
    # ordinary_finite
    check_point(0x4000000000000000, 0x40098e64b8d4ddae, 2)
    # ordinary_finite
    check_point(0x400921fb54442d18, 0x401c30be68a7d4a4, 2)
    # ordinary_finite
    check_point(0xc00921fb54442d18, 0x3fd37dd206d09aa0, 2)
    # ordinary_finite
    check_point(0xc03e000000000000, 0x3fa1111111110f50, 2)
    # ordinary_finite
    check_point(0x403e000000000000, 0x4254bc07831e0763, 2)
    # ordinary_finite
    check_point(0xc085e00000000000, 0x3f5767dce434a9b1, 2)
    # ordinary_finite
    check_point(0x4086200000000000, 0x7f2f22a8da9c46c9, 2)
    # ordinary_finite
    check_point(0x4086280000000000, 0x7f4520fc26ec0a8c, 2)
    # ordinary_finite
    check_point(0x40862d999999999a, 0x7f5540ceac93fcbc, 2)
    # ordinary_finite
    check_point(0x40862e3d70a3d70a, 0x7f57054ab99dd392, 2)
    # ordinary_finite
    check_point(0x40862e42fefa39ef, 0x7f571547652b8264, 2)
    # ordinary_finite
    check_point(0x40862e42fefa39ee, 0x7f571547652b7f82, 2)
    # scipy_overflow_clip
    check_point(0x40862e42fefa39f0, 0x7ff0000000000000, 0)
    # scipy_overflow_clip
    check_point(0x4086300000000000, 0x7ff0000000000000, 0)
    # scipy_overflow_clip
    check_point(0x4087480000000000, 0x7ff0000000000000, 0)
    # scipy_overflow_clip
    check_point(0x4087500000000000, 0x7ff0000000000000, 0)
    # scipy_overflow_clip
    check_point(0x4090000000000000, 0x7ff0000000000000, 0)
    # tiny_near_one
    check_point(0x01a56e1fc2f8f359, 0x3ff0000000000000, 0)
    # tiny_near_one
    check_point(0x81a56e1fc2f8f359, 0x3ff0000000000000, 0)
    # tiny_near_one
    check_point(0x3c9cd2b297d889bc, 0x3ff0000000000000, 0)
    # tiny_near_one
    check_point(0xbc9cd2b297d889bc, 0x3ff0000000000000, 0)
    # ordinary_finite
    check_point(0x3f50000000000000, 0x3ff002002aad5577, 2)
    # ordinary_finite
    check_point(0xbf50000000000000, 0x3feffc0055500044, 2)
    # ordinary_finite
    check_point(0x3f50000000000001, 0x3ff002002aad5577, 2)
    # ordinary_finite
    check_point(0x3f4fffffffffffff, 0x3ff002002aad5577, 2)
    # ordinary_finite
    check_point(0x3f60000000000000, 0x3ff00400aac00222, 2)
    # ordinary_finite
    check_point(0xbf60000000000000, 0x3feff801552aaeef, 2)
    # ordinary_finite
    check_point(0x3f60000000000001, 0x3ff00400aac00222, 2)
    # ordinary_finite
    check_point(0x3f5fffffffffffff, 0x3ff00400aac00222, 2)
    # ordinary_finite
    check_point(0x3f70000000000000, 0x3ff00802ab55777d, 2)
    # ordinary_finite
    check_point(0xbf70000000000000, 0x3feff00554004439, 2)
    # ordinary_finite
    check_point(0x3f70000000000001, 0x3ff00802ab55777d, 2)
    # ordinary_finite
    check_point(0x3f6fffffffffffff, 0x3ff00802ab55777d, 2)
    # ordinary_finite
    check_point(0x3f80000000000000, 0x3ff0100ab00222d8, 2)
    # ordinary_finite
    check_point(0xbf80000000000000, 0x3fefe0154aaeed83, 2)
    # ordinary_finite
    check_point(0x3f80000000000001, 0x3ff0100ab00222d8, 2)
    # ordinary_finite
    check_point(0x3f7fffffffffffff, 0x3ff0100ab00222d8, 2)
    # ordinary_finite
    check_point(0x3f90000000000000, 0x3ff0202ad5778e46, 2)
    # ordinary_finite
    check_point(0xbf90000000000000, 0x3fefc055004416db, 2)
    # ordinary_finite
    check_point(0x3f90000000000001, 0x3ff0202ad5778e46, 2)
    # ordinary_finite
    check_point(0x3f8fffffffffffff, 0x3ff0202ad5778e46, 2)
    # ordinary_finite
    check_point(0x3fa0000000000000, 0x3ff040ac0224fd93, 2)
    # ordinary_finite
    check_point(0xbfa0000000000000, 0x3fef8152aee9450e, 2)
    # ordinary_finite
    check_point(0x3fa0000000000001, 0x3ff040ac0224fd93, 2)
    # ordinary_finite
    check_point(0x3f9fffffffffffff, 0x3ff040ac0224fd93, 2)
    # ordinary_finite
    check_point(0x3fb0000000000000, 0x3ff082b577d34ed8, 2)
    # ordinary_finite
    check_point(0xbfb0000000000000, 0x3fef0540438fd5c3, 2)
    # ordinary_finite
    check_point(0x3fb0000000000001, 0x3ff082b577d34ed8, 2)
    # ordinary_finite
    check_point(0x3fafffffffffffff, 0x3ff082b577d34ed8, 2)
    # ordinary_finite
    check_point(0x3fc0000000000000, 0x3ff10b022db7ae68, 2)
    # ordinary_finite
    check_point(0xbfc0000000000000, 0x3fee14aed893eef4, 2)
    # ordinary_finite
    check_point(0x3fc0000000000001, 0x3ff10b022db7ae68, 2)
    # ordinary_finite
    check_point(0x3fbfffffffffffff, 0x3ff10b022db7ae68, 2)
    # ordinary_finite
    check_point(0x3fd0000000000000, 0x3ff22d78f0fa061a, 2)
    # ordinary_finite
    check_point(0xbfd0000000000000, 0x3fec5041854df7d4, 2)
    # ordinary_finite
    check_point(0x3fd0000000000001, 0x3ff22d78f0fa061a, 2)
    # ordinary_finite
    check_point(0x3fcfffffffffffff, 0x3ff22d78f0fa061a, 2)
    # ordinary_finite
    check_point(0x3fe0000000000000, 0x3ff4c2531c3c0d38, 2)
    # ordinary_finite
    check_point(0xbfe0000000000000, 0x3fe92e9a0720d3ec, 2)
    # ordinary_finite
    check_point(0x3fe0000000000001, 0x3ff4c2531c3c0d38, 2)
    # ordinary_finite
    check_point(0x3fdfffffffffffff, 0x3ff4c2531c3c0d37, 2)
    # ordinary_finite
    check_point(0x3ff0000000000001, 0x3ffb7e151628aed4, 2)
    # ordinary_finite
    check_point(0x3fefffffffffffff, 0x3ffb7e151628aed2, 2)
    # ordinary_finite
    check_point(0x4000000000000001, 0x40098e64b8d4ddb0, 2)
    # ordinary_finite
    check_point(0x3fffffffffffffff, 0x40098e64b8d4ddad, 2)
    # ordinary_finite
    check_point(0x4010000000000000, 0x402acc902e273a58, 2)
    # ordinary_finite
    check_point(0xc010000000000000, 0x3fcf69f5523ef618, 2)
    # ordinary_finite
    check_point(0x4010000000000001, 0x402acc902e273a5e, 2)
    # ordinary_finite
    check_point(0x400fffffffffffff, 0x402acc902e273a56, 2)
    # ordinary_finite
    check_point(0x4020000000000000, 0x407747ea7d470c6e, 2)
    # ordinary_finite
    check_point(0xc020000000000000, 0x3fbffd407bdf7dfb, 2)
    # ordinary_finite
    check_point(0x4020000000000001, 0x407747ea7d470c78, 2)
    # ordinary_finite
    check_point(0x401fffffffffffff, 0x407747ea7d470c69, 2)
    # ordinary_finite
    check_point(0x4030000000000000, 0x4120f2ebb0a80020, 2)
    # ordinary_finite
    check_point(0xc030000000000000, 0x3fafffffc395488a, 2)
    # ordinary_finite
    check_point(0x4030000000000001, 0x4120f2ebb0a80030, 2)
    # ordinary_finite
    check_point(0x402fffffffffffff, 0x4120f2ebb0a80018, 2)
    # ordinary_finite
    check_point(0x4040000000000000, 0x4281f43fcc4b65ec, 2)
    # ordinary_finite
    check_point(0xc040000000000000, 0x3f9fffffffffff8e, 2)
    # ordinary_finite
    check_point(0x4040000000000001, 0x4281f43fcc4b660f, 2)
    # ordinary_finite
    check_point(0x403fffffffffffff, 0x4281f43fcc4b65db, 2)
    # ordinary_finite
    check_point(0xbff80492efd95f78, 0x3fe090f2ad5b1862, 2)
    # ordinary_finite
    check_point(0x4016f5a42bc44d6c, 0x404b01a9f3b5f258, 2)
    # ordinary_finite
    check_point(0xc042d7c4f0dbae43, 0x3f9b2c0f8949ae49, 2)
    # ordinary_finite
    check_point(0x403d7c7eb89575c2, 0x42493e0ebcac6681, 2)
    # ordinary_finite
    check_point(0xc022f09b98e21deb, 0x3fbb07e46d073565, 2)
    # ordinary_finite
    check_point(0x4034ffdae5f31c70, 0x418dedf990f125c0, 2)
    # ordinary_finite
    check_point(0x40262c73c94db113, 0x40b7023815eddd42, 2)
    # ordinary_finite
    check_point(0xc01674f7de1f5a2a, 0x3fc6b752979dd4c9, 2)
    # ordinary_finite
    check_point(0xc00779c58f059cb4, 0x3fd4a6819b3b0075, 2)
    # ordinary_finite
    check_point(0x402cf4eadef4c3f3, 0x41005bef97eb9ca0, 2)
    # ordinary_finite
    check_point(0xc03b8cefb7495528, 0x3fa29583298a9c05, 2)
    # ordinary_finite
    check_point(0xc034c95078fba438, 0x3fa8a1aa8b8dc407, 2)
    # ordinary_finite
    check_point(0x4042870834a177b1, 0x42f2fe28a05ee7e4, 2)
    # ordinary_finite
    check_point(0x403093720b6da085, 0x412d1a0b439124d9, 2)
    # ordinary_finite
    check_point(0xc0003cc333e25764, 0x3fdb63ba2f84df8a, 2)
    # ordinary_finite
    check_point(0xc035a2b997247058, 0x3fa7aa26a5c2fbd3, 2)
    # ordinary_finite
    check_point(0xc02f892e696ae1c3, 0x3fb03c487b4cf2c8, 2)
    # ordinary_finite
    check_point(0x403fb90143479e4d, 0x427b730d9e911e48, 2)
    # ordinary_finite
    check_point(0xc0436ca48bc9c678, 0x3f9a5bce82523855, 2)
    # ordinary_finite
    check_point(0xc008364fb6c13d48, 0x3fd41f03081fdab0, 2)
    # ordinary_finite
    check_point(0xbfccfb6ab6401f80, 0x3feca2c7c6ba368b, 2)
    # ordinary_finite
    check_point(0x4028c34a288639dd, 0x40d2cc4b53626daa, 2)
    # ordinary_finite
    check_point(0x404281fee4f8f808, 0x42f2478864679c74, 2)
    # ordinary_finite
    check_point(0xc03280fa8265ca79, 0x3fabab82625a5782, 2)
    # ordinary_finite
    check_point(0x403d3b24dfd63450, 0x4243b9e2ec01857a, 2)
    # ordinary_finite
    check_point(0xc036fbfd84bcdcd6, 0x3fa646aa84e2093d, 2)
    # ordinary_finite
    check_point(0x403a228f979e23f3, 0x41ffee93fde3562d, 2)
    # ordinary_finite
    check_point(0xc03257d1b85cdfd6, 0x3fabe998d3bec15c, 2)
    # ordinary_finite
    check_point(0xc0304e81099b88d2, 0x3faf65f1a0d34717, 2)
    # ordinary_finite
    check_point(0x4036854cdb3e5b00, 0x41aff0d763d531a1, 2)
    # ordinary_finite
    check_point(0x403e7180d979904a, 0x425fd537f90a4041, 2)
    # ordinary_finite
    check_point(0x4022223c494f1d20, 0x408ddb276788dbba, 2)
    # scipy_overflow_clip
    check_point(0x485cdb06c7fbd143, 0x7ff0000000000000, 0)
    # ordinary_finite
    check_point(0xc79010e238c119e5, 0x384fde5f0aebaf7b, 2)
    # scipy_overflow_clip
    check_point(0x4410d556c9bfce91, 0x7ff0000000000000, 0)
    # ordinary_finite
    check_point(0xeea7fbdcf288ad42, 0x1135590359036725, 2)
    # ordinary_finite
    check_point(0xd0a8178029161c0e, 0x2f354086031086e4, 2)
    # ordinary_finite
    check_point(0xe33a6f1391deb51c, 0x1ca35e7b9743af20, 2)
    # ordinary_finite
    check_point(0xda4dc17a99a09f06, 0x259134ed17e1ca62, 2)
    # ordinary_finite
    check_point(0xd9efeecbfe0a2e00, 0x25f0089ea343f595, 2)
    # tiny_near_one
    check_point(0x351fe6e92e41e83b, 0x3ff0000000000000, 0)
    # tiny_near_one
    check_point(0xa34d9219a020f028, 0x3ff0000000000000, 0)
    # scipy_overflow_clip
    check_point(0x7b403f94c3f907f0, 0x7ff0000000000000, 0)
    # tiny_near_one
    check_point(0xac4d7b3f4044ddd4, 0x3ff0000000000000, 0)
    # tiny_near_one
    check_point(0x166ddf46ba8eae59, 0x3ff0000000000000, 0)
    # ordinary_finite
    check_point(0xec16f6c0948b3099, 0x13c64bbf4ad97ef7, 2)
    # scipy_overflow_clip
    check_point(0x795b9b69f95d38a9, 0x7ff0000000000000, 0)
    # tiny_near_one
    check_point(0x372fc057bd7caca6, 0x3ff0000000000000, 0)
    print("exprel: 149 oracle lanes and shape/contract checks passed")
