"""Offline scipy.special.log1p replay: shared Log1p kernel and frozen witnesses."""

from std.collections import List
from std.math import isfinite, isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, numpy_log1p, scipy_special_log1p
from mojj.numpy_unary import UnaryRegistry
from mojj.scientific import Log1p


def check_value(got: Float64, expected: UInt64, max_steps: UInt64) raises:
    var bits = bitcast[DType.uint64](got)
    var want = bitcast[DType.float64](expected)
    if isnan(want):
        assert_true(isnan(got))
    elif not isfinite(want) or want == 0.0:
        assert_equal(bits, expected)
    else:
        assert_true(isfinite(got) and got != 0.0)
        assert_equal(bits >> 63, expected >> 63)
        assert_true(max(bits, expected) - min(bits, expected) <= max_steps)


def check_point(x: UInt64, math_bits: UInt64, numpy_bits: UInt64, scipy_bits: UInt64) raises:
    var value = bitcast[DType.float64](x)
    var kernel = Log1p.apply(value)
    for reference in [math_bits, numpy_bits, scipy_bits]:
        check_value(kernel, reference, 4)
    for got in [
        scipy_special_log1p(Noun(value)).as_float(),
        Expr["scipy.special.log1p"].monad(Noun(value)).as_float(),
        numpy_log1p(Noun(value)).as_float(),
    ]:
        check_value(got, bitcast[DType.uint64](kernel), 0)


def same(actual: Noun, expected: Noun) raises:
    assert_equal(actual.dims(), expected.dims())
    assert_true(actual.is_float64())
    for i in range(expected.length()):
        check_value(
            actual.at(i).as_float(),
            bitcast[DType.uint64](expected.at(i).as_float()),
            4,
        )


def check_shapes() raises:
    var lanes = Noun(List[Float64]([-0.5, 0.0, 0.5, 1.0, 2.0, 10.0]))
    var want = Noun(List[Float64]([
        Log1p.apply(-0.5), Log1p.apply(0.0), Log1p.apply(0.5),
        Log1p.apply(1.0), Log1p.apply(2.0), Log1p.apply(10.0),
    ]))
    same(scipy_special_log1p(lanes), want)
    same(Expr["scipy.special.log1p"].monad(lanes), want)
    same(Expr["scipy.special.log1p of numpy.positive"].monad(lanes), want)
    assert_equal(scipy_special_log1p(lanes).dims(), lanes.dims())

    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    same(scipy_special_log1p(empty), empty)
    same(Expr["scipy.special.log1p"].monad(empty), empty)

    var shaped = Noun(List[Float64]([0.5, 1.0, -0.5, 2.0])).with_shape([2, 2])
    var out = scipy_special_log1p(shaped)
    assert_equal(out.dims(), [2, 2])
    var owned = scipy_special_log1p(shaped)
    owned.float_values[0] = 99.0
    assert_equal(shaped.float_values[0], 0.5)

    for value in [Noun(1), Noun(List[Int]([0, 1]))]:
        with assert_raises(contains="Float64"):
            _ = scipy_special_log1p(value)
    with assert_raises(contains="scipy_special_log1p requires one argument"):
        _ = Expr["scipy.special.log1p"].dyad(shaped, shaped)
    comptime assert Expr["scipy.special.log1p axis 0"].ast.error != ""
    assert_equal(Expr["scipy.special.log1p"].describe(), "scipy.special.log1p")
    assert_equal(
        Expr["scipy.special.log1p of numpy.positive"].describe(),
        "compose_all(scipy.special.log1p, numpy.positive)",
    )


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
    comptime assert UnaryRegistry.index("numpy_i0") == 51
    comptime assert UnaryRegistry.index("scipy_special_i0") == 52
    comptime assert UnaryRegistry.index("scipy_special_i1") == 53
    comptime assert UnaryRegistry.index("scipy_special_cbrt") == 54
    comptime assert UnaryRegistry.index("scipy_special_log1p") == 55


def check_frozen() raises:
    check_point(UInt64(0x0000000000000000), UInt64(0x0000000000000000), UInt64(0x0000000000000000), UInt64(0x0000000000000000))
    check_point(UInt64(0x0000000000000001), UInt64(0x0000000000000001), UInt64(0x0000000000000001), UInt64(0x0000000000000001))
    check_point(UInt64(0x000fffffffffffff), UInt64(0x000fffffffffffff), UInt64(0x000fffffffffffff), UInt64(0x000fffffffffffff))
    check_point(UInt64(0x0010000000000000), UInt64(0x0010000000000000), UInt64(0x0010000000000000), UInt64(0x0010000000000000))
    check_point(UInt64(0x3c8fffffffffffff), UInt64(0x3c8fffffffffffff), UInt64(0x3c8fffffffffffff), UInt64(0x3c8fffffffffffff))
    check_point(UInt64(0x3c90000000000000), UInt64(0x3c90000000000000), UInt64(0x3c90000000000000), UInt64(0x3c90000000000000))
    check_point(UInt64(0x3c90000000000001), UInt64(0x3c90000000000001), UInt64(0x3c90000000000001), UInt64(0x3c90000000000001))
    check_point(UInt64(0x3c9fffffffffffff), UInt64(0x3c9fffffffffffff), UInt64(0x3c9fffffffffffff), UInt64(0x3c9fffffffffffff))
    check_point(UInt64(0x3ca0000000000000), UInt64(0x3ca0000000000000), UInt64(0x3ca0000000000000), UInt64(0x3ca0000000000000))
    check_point(UInt64(0x3ca0000000000001), UInt64(0x3ca0000000000001), UInt64(0x3ca0000000000001), UInt64(0x3ca0000000000001))
    check_point(UInt64(0x3cafffffffffffff), UInt64(0x3caffffffffffffe), UInt64(0x3caffffffffffffe), UInt64(0x3caffffffffffffe))
    check_point(UInt64(0x3cb0000000000000), UInt64(0x3cafffffffffffff), UInt64(0x3cafffffffffffff), UInt64(0x3cafffffffffffff))
    check_point(UInt64(0x3cb0000000000001), UInt64(0x3cb0000000000000), UInt64(0x3cb0000000000000), UInt64(0x3cb0000000000000))
    check_point(UInt64(0x3e1fffffffffffff), UInt64(0x3e1fffffff7fffff), UInt64(0x3e1fffffff7fffff), UInt64(0x3e1fffffff7fffff))
    check_point(UInt64(0x3e20000000000000), UInt64(0x3e1fffffff800000), UInt64(0x3e1fffffff800000), UInt64(0x3e1fffffff800000))
    check_point(UInt64(0x3e20000000000001), UInt64(0x3e1fffffff800002), UInt64(0x3e1fffffff800002), UInt64(0x3e1fffffff800002))
    check_point(UInt64(0x3e2fffffffffffff), UInt64(0x3e2ffffffeffffff), UInt64(0x3e2ffffffeffffff), UInt64(0x3e2ffffffeffffff))
    check_point(UInt64(0x3e30000000000000), UInt64(0x3e2fffffff000000), UInt64(0x3e2fffffff000000), UInt64(0x3e2fffffff000000))
    check_point(UInt64(0x3e30000000000001), UInt64(0x3e2fffffff000002), UInt64(0x3e2fffffff000002), UInt64(0x3e2fffffff000002))
    check_point(UInt64(0x3e3fffffffffffff), UInt64(0x3e3ffffffdffffff), UInt64(0x3e3ffffffdffffff), UInt64(0x3e3ffffffdffffff))
    check_point(UInt64(0x3e40000000000000), UInt64(0x3e3ffffffe000000), UInt64(0x3e3ffffffe000000), UInt64(0x3e3ffffffe000000))
    check_point(UInt64(0x3e40000000000001), UInt64(0x3e3ffffffe000002), UInt64(0x3e3ffffffe000002), UInt64(0x3e3ffffffe000002))
    check_point(UInt64(0x3fda827999fcef31), UInt64(0x3fd62e42fefa39ee), UInt64(0x3fd62e42fefa39ee), UInt64(0x3fd62e42fefa39ee))
    check_point(UInt64(0x3fda827999fcef32), UInt64(0x3fd62e42fefa39ef), UInt64(0x3fd62e42fefa39ef), UInt64(0x3fd62e42fefa39ef))
    check_point(UInt64(0x3fda827999fcef33), UInt64(0x3fd62e42fefa39f0), UInt64(0x3fd62e42fefa39f0), UInt64(0x3fd62e42fefa39f0))
    check_point(UInt64(0x3fdfffffffffffff), UInt64(0x3fd9f323ecbf984b), UInt64(0x3fd9f323ecbf984b), UInt64(0x3fd9f323ecbf984c))
    check_point(UInt64(0x3fe0000000000000), UInt64(0x3fd9f323ecbf984c), UInt64(0x3fd9f323ecbf984c), UInt64(0x3fd9f323ecbf984c))
    check_point(UInt64(0x3fe0000000000001), UInt64(0x3fd9f323ecbf984d), UInt64(0x3fd9f323ecbf984d), UInt64(0x3fd9f323ecbf984c))
    check_point(UInt64(0x3fefffffffffffff), UInt64(0x3fe62e42fefa39ef), UInt64(0x3fe62e42fefa39ef), UInt64(0x3fe62e42fefa39ef))
    check_point(UInt64(0x3ff0000000000000), UInt64(0x3fe62e42fefa39ef), UInt64(0x3fe62e42fefa39ef), UInt64(0x3fe62e42fefa39ef))
    check_point(UInt64(0x3ff0000000000001), UInt64(0x3fe62e42fefa39f0), UInt64(0x3fe62e42fefa39f0), UInt64(0x3fe62e42fefa39ef))
    check_point(UInt64(0x3fffffffffffffff), UInt64(0x3ff193ea7aad030a), UInt64(0x3ff193ea7aad030a), UInt64(0x3ff193ea7aad030b))
    check_point(UInt64(0x4000000000000000), UInt64(0x3ff193ea7aad030b), UInt64(0x3ff193ea7aad030b), UInt64(0x3ff193ea7aad030b))
    check_point(UInt64(0x4000000000000001), UInt64(0x3ff193ea7aad030b), UInt64(0x3ff193ea7aad030b), UInt64(0x3ff193ea7aad030b))
    check_point(UInt64(0x4023ffffffffffff), UInt64(0x40032ee3b77f374b), UInt64(0x40032ee3b77f374b), UInt64(0x40032ee3b77f374b))
    check_point(UInt64(0x4024000000000000), UInt64(0x40032ee3b77f374c), UInt64(0x40032ee3b77f374c), UInt64(0x40032ee3b77f374c))
    check_point(UInt64(0x4024000000000001), UInt64(0x40032ee3b77f374c), UInt64(0x40032ee3b77f374c), UInt64(0x40032ee3b77f374c))
    check_point(UInt64(0x7fefffffffffffff), UInt64(0x40862e42fefa39ef), UInt64(0x40862e42fefa39ef), UInt64(0x40862e42fefa39ef))
    check_point(UInt64(0x7ff0000000000000), UInt64(0x7ff0000000000000), UInt64(0x7ff0000000000000), UInt64(0x7ff0000000000000))
    check_point(UInt64(0x7ff0000000000001), UInt64(0x7ff8000000000000), UInt64(0x7ff0000000000001), UInt64(0x7ff8000000000001))
    check_point(UInt64(0x7ff8000000000000), UInt64(0x7ff8000000000000), UInt64(0x7ff8000000000000), UInt64(0x7ff8000000000000))
    check_point(UInt64(0x7ff8000000012345), UInt64(0x7ff8000000000000), UInt64(0x7ff8000000012345), UInt64(0x7ff8000000012345))
    check_point(UInt64(0x8000000000000000), UInt64(0x8000000000000000), UInt64(0x8000000000000000), UInt64(0x8000000000000000))
    check_point(UInt64(0x8000000000000001), UInt64(0x8000000000000001), UInt64(0x8000000000000001), UInt64(0x8000000000000001))
    check_point(UInt64(0x800fffffffffffff), UInt64(0x800fffffffffffff), UInt64(0x800fffffffffffff), UInt64(0x800fffffffffffff))
    check_point(UInt64(0x8010000000000000), UInt64(0x8010000000000000), UInt64(0x8010000000000000), UInt64(0x8010000000000000))
    check_point(UInt64(0xbc8fffffffffffff), UInt64(0xbc8fffffffffffff), UInt64(0xbc8fffffffffffff), UInt64(0xbc8fffffffffffff))
    check_point(UInt64(0xbc90000000000000), UInt64(0xbc90000000000000), UInt64(0xbc90000000000000), UInt64(0xbc90000000000000))
    check_point(UInt64(0xbc90000000000001), UInt64(0xbc90000000000001), UInt64(0xbc90000000000001), UInt64(0xbc90000000000001))
    check_point(UInt64(0xbc9fffffffffffff), UInt64(0xbc9fffffffffffff), UInt64(0xbc9fffffffffffff), UInt64(0xbc9fffffffffffff))
    check_point(UInt64(0xbca0000000000000), UInt64(0xbca0000000000000), UInt64(0xbca0000000000000), UInt64(0xbca0000000000000))
    check_point(UInt64(0xbca0000000000001), UInt64(0xbca0000000000001), UInt64(0xbca0000000000001), UInt64(0xbca0000000000001))
    check_point(UInt64(0xbcafffffffffffff), UInt64(0xbcb0000000000000), UInt64(0xbcb0000000000000), UInt64(0xbcb0000000000000))
    check_point(UInt64(0xbcb0000000000000), UInt64(0xbcb0000000000001), UInt64(0xbcb0000000000000), UInt64(0xbcb0000000000001))
    check_point(UInt64(0xbcb0000000000001), UInt64(0xbcb0000000000002), UInt64(0xbcb0000000000002), UInt64(0xbcb0000000000002))
    check_point(UInt64(0xbe1fffffffffffff), UInt64(0xbe20000000400000), UInt64(0xbe200000003fffff), UInt64(0xbe20000000400000))
    check_point(UInt64(0xbe20000000000000), UInt64(0xbe20000000400000), UInt64(0xbe20000000400000), UInt64(0xbe20000000400000))
    check_point(UInt64(0xbe20000000000001), UInt64(0xbe20000000400001), UInt64(0xbe20000000400001), UInt64(0xbe20000000400001))
    check_point(UInt64(0xbe2fffffffffffff), UInt64(0xbe30000000800000), UInt64(0xbe300000007fffff), UInt64(0xbe30000000800000))
    check_point(UInt64(0xbe30000000000000), UInt64(0xbe30000000800000), UInt64(0xbe30000000800000), UInt64(0xbe30000000800000))
    check_point(UInt64(0xbe30000000000001), UInt64(0xbe30000000800001), UInt64(0xbe30000000800001), UInt64(0xbe30000000800001))
    check_point(UInt64(0xbe3fffffffffffff), UInt64(0xbe40000001000000), UInt64(0xbe40000000ffffff), UInt64(0xbe40000001000000))
    check_point(UInt64(0xbe40000000000000), UInt64(0xbe40000001000000), UInt64(0xbe40000001000000), UInt64(0xbe40000001000000))
    check_point(UInt64(0xbe40000000000001), UInt64(0xbe40000001000001), UInt64(0xbe40000001000001), UInt64(0xbe40000001000001))
    check_point(UInt64(0xbfd2bec333018866), UInt64(0xbfd62e42fefa39ee), UInt64(0xbfd62e42fefa39ee), UInt64(0xbfd62e42fefa39ee))
    check_point(UInt64(0xbfd2bec333018867), UInt64(0xbfd62e42fefa39ef), UInt64(0xbfd62e42fefa39ef), UInt64(0xbfd62e42fefa39f1))
    check_point(UInt64(0xbfd2bec333018868), UInt64(0xbfd62e42fefa39f1), UInt64(0xbfd62e42fefa39f1), UInt64(0xbfd62e42fefa39f1))
    check_point(UInt64(0xbfdfffffffffffff), UInt64(0xbfe62e42fefa39ee), UInt64(0xbfe62e42fefa39ee), UInt64(0xbfe62e42fefa39ef))
    check_point(UInt64(0xbfe0000000000000), UInt64(0xbfe62e42fefa39ef), UInt64(0xbfe62e42fefa39ef), UInt64(0xbfe62e42fefa39ef))
    check_point(UInt64(0xbfe0000000000001), UInt64(0xbfe62e42fefa39f1), UInt64(0xbfe62e42fefa39f1), UInt64(0xbfe62e42fefa39f1))
    check_point(UInt64(0xbfeffffffffffffe), UInt64(0xc04205966f2b4f12), UInt64(0xc04205966f2b4f12), UInt64(0xc04205966f2b4f12))
    check_point(UInt64(0xbfefffffffffffff), UInt64(0xc0425e4f7b2737fa), UInt64(0xc0425e4f7b2737fa), UInt64(0xc0425e4f7b2737fa))
    check_point(UInt64(0xbff0000000000000), UInt64(0xfff0000000000000), UInt64(0xfff0000000000000), UInt64(0xfff0000000000000))
    check_point(UInt64(0xbff0000000000001), UInt64(0x7ff8000000000000), UInt64(0x7ff8000000000000), UInt64(0x7ff8000000000000))
    check_point(UInt64(0xbff0000000000002), UInt64(0x7ff8000000000000), UInt64(0x7ff8000000000000), UInt64(0x7ff8000000000000))
    check_point(UInt64(0xbfffffffffffffff), UInt64(0x7ff8000000000000), UInt64(0x7ff8000000000000), UInt64(0x7ff8000000000000))
    check_point(UInt64(0xc000000000000000), UInt64(0x7ff8000000000000), UInt64(0x7ff8000000000000), UInt64(0x7ff8000000000000))
    check_point(UInt64(0xc000000000000001), UInt64(0x7ff8000000000000), UInt64(0x7ff8000000000000), UInt64(0x7ff8000000000000))
    check_point(UInt64(0xc023ffffffffffff), UInt64(0x7ff8000000000000), UInt64(0x7ff8000000000000), UInt64(0x7ff8000000000000))
    check_point(UInt64(0xc024000000000000), UInt64(0x7ff8000000000000), UInt64(0x7ff8000000000000), UInt64(0x7ff8000000000000))
    check_point(UInt64(0xc024000000000001), UInt64(0x7ff8000000000000), UInt64(0x7ff8000000000000), UInt64(0x7ff8000000000000))
    check_point(UInt64(0xffefffffffffffff), UInt64(0x7ff8000000000000), UInt64(0x7ff8000000000000), UInt64(0x7ff8000000000000))
    check_point(UInt64(0xfff0000000000000), UInt64(0x7ff8000000000000), UInt64(0x7ff8000000000000), UInt64(0x7ff8000000000000))
    check_point(UInt64(0xfff0000000000001), UInt64(0x7ff8000000000000), UInt64(0xfff0000000000001), UInt64(0xfff8000000000001))
    check_point(UInt64(0xfff8000000000000), UInt64(0x7ff8000000000000), UInt64(0xfff8000000000000), UInt64(0xfff8000000000000))
    check_point(UInt64(0xfff8000000012345), UInt64(0x7ff8000000000000), UInt64(0xfff8000000012345), UInt64(0xfff8000000012345))

def main() raises:
    check_registry()
    check_shapes()
    check_frozen()
