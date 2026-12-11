"""Offline scipy.special.cbrt replay: shared _Libm cbrt kernel and frozen witnesses."""

from std.collections import List
from std.math import isfinite, isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, numpy_cbrt, scipy_special_cbrt
from mojj.numpy_unary import UnaryRegistry
from mojj.scientific import _Libm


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
    var kernel = _Libm["cbrt"].apply(value)
    for reference in [math_bits, numpy_bits, scipy_bits]:
        check_value(kernel, reference, 4)
    for got in [
        scipy_special_cbrt(Noun(value)).as_float(),
        Expr["scipy.special.cbrt"].monad(Noun(value)).as_float(),
        numpy_cbrt(Noun(value)).as_float(),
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
    var lanes = Noun(List[Float64]([-8.0, -1.0, -0.0, 0.0, 1.0, 8.0, 27.0]))
    var want = Noun(List[Float64]([-2.0, -1.0, -0.0, 0.0, 1.0, 2.0, 3.0]))
    same(scipy_special_cbrt(lanes), want)
    same(Expr["scipy.special.cbrt"].monad(lanes), want)
    same(Expr["scipy.special.cbrt of numpy.positive"].monad(lanes), want)
    assert_equal(scipy_special_cbrt(lanes).dims(), lanes.dims())

    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    same(scipy_special_cbrt(empty), empty)
    same(Expr["scipy.special.cbrt"].monad(empty), empty)

    var shaped = Noun(List[Float64]([8.0, 1.0, -8.0, -1.0])).with_shape([2, 2])
    var out = scipy_special_cbrt(shaped)
    assert_equal(out.dims(), [2, 2])
    var owned = scipy_special_cbrt(shaped)
    owned.float_values[0] = 99.0
    assert_equal(shaped.float_values[0], 8.0)

    for value in [Noun(1), Noun(List[Int]([0, 1]))]:
        with assert_raises(contains="Float64"):
            _ = scipy_special_cbrt(value)
    with assert_raises(contains="scipy_special_cbrt requires one argument"):
        _ = Expr["scipy.special.cbrt"].dyad(shaped, shaped)
    comptime assert Expr["scipy.special.cbrt axis 0"].ast.error != ""
    assert_equal(Expr["scipy.special.cbrt"].describe(), "scipy.special.cbrt")
    assert_equal(
        Expr["scipy.special.cbrt of numpy.positive"].describe(),
        "compose_all(scipy.special.cbrt, numpy.positive)",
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


def check_frozen() raises:
    check_point(UInt64(0x0000000000000000), UInt64(0x0000000000000000), UInt64(0x0000000000000000), UInt64(0x0000000000000000))
    check_point(UInt64(0x0000000000000001), UInt64(0x2990000000000000), UInt64(0x2990000000000000), UInt64(0x2990000000000000))
    check_point(UInt64(0x000fffffffffffff), UInt64(0x2aa428a2f98d728a), UInt64(0x2aa428a2f98d728a), UInt64(0x2aa428a2f98d728a))
    check_point(UInt64(0x0010000000000000), UInt64(0x2aa428a2f98d728b), UInt64(0x2aa428a2f98d728b), UInt64(0x2aa428a2f98d728b))
    check_point(UInt64(0x2d2fffffffffffff), UInt64(0x39b0000000000000), UInt64(0x39b0000000000000), UInt64(0x39b0000000000000))
    check_point(UInt64(0x2d30000000000000), UInt64(0x39b0000000000000), UInt64(0x39b0000000000000), UInt64(0x39b0000000000000))
    check_point(UInt64(0x2d30000000000001), UInt64(0x39b0000000000000), UInt64(0x39b0000000000000), UInt64(0x39b0000000000000))
    check_point(UInt64(0x3fefffffffffffff), UInt64(0x3ff0000000000000), UInt64(0x3ff0000000000000), UInt64(0x3ff0000000000000))
    check_point(UInt64(0x3ff0000000000000), UInt64(0x3ff0000000000000), UInt64(0x3ff0000000000000), UInt64(0x3ff0000000000000))
    check_point(UInt64(0x3ff0000000000001), UInt64(0x3ff0000000000000), UInt64(0x3ff0000000000000), UInt64(0x3ff0000000000000))
    check_point(UInt64(0x3fffffffffffffff), UInt64(0x3ff428a2f98d728b), UInt64(0x3ff428a2f98d728b), UInt64(0x3ff428a2f98d728b))
    check_point(UInt64(0x4000000000000000), UInt64(0x3ff428a2f98d728b), UInt64(0x3ff428a2f98d728b), UInt64(0x3ff428a2f98d728b))
    check_point(UInt64(0x4000000000000001), UInt64(0x3ff428a2f98d728b), UInt64(0x3ff428a2f98d728b), UInt64(0x3ff428a2f98d728b))
    check_point(UInt64(0x401fffffffffffff), UInt64(0x4000000000000000), UInt64(0x4000000000000000), UInt64(0x4000000000000000))
    check_point(UInt64(0x4020000000000000), UInt64(0x4000000000000000), UInt64(0x4000000000000000), UInt64(0x4000000000000000))
    check_point(UInt64(0x4020000000000001), UInt64(0x4000000000000000), UInt64(0x4000000000000000), UInt64(0x4000000000000000))
    check_point(UInt64(0x403affffffffffff), UInt64(0x4008000000000000), UInt64(0x4008000000000000), UInt64(0x4008000000000000))
    check_point(UInt64(0x403b000000000000), UInt64(0x4008000000000000), UInt64(0x4008000000000000), UInt64(0x4008000000000000))
    check_point(UInt64(0x403b000000000001), UInt64(0x4008000000000000), UInt64(0x4008000000000000), UInt64(0x4008000000000000))
    check_point(UInt64(0x782fffffffffffff), UInt64(0x52b0000000000000), UInt64(0x52b0000000000000), UInt64(0x52b0000000000000))
    check_point(UInt64(0x7830000000000000), UInt64(0x52b0000000000000), UInt64(0x52b0000000000000), UInt64(0x52b0000000000000))
    check_point(UInt64(0x7830000000000001), UInt64(0x52b0000000000000), UInt64(0x52b0000000000000), UInt64(0x52b0000000000000))
    check_point(UInt64(0x7fefffffffffffff), UInt64(0x554428a2f98d728b), UInt64(0x554428a2f98d728b), UInt64(0x554428a2f98d728b))
    check_point(UInt64(0x7ff0000000000000), UInt64(0x7ff0000000000000), UInt64(0x7ff0000000000000), UInt64(0x7ff0000000000000))
    check_point(UInt64(0x7ff0000000000001), UInt64(0x7ff8000000000000), UInt64(0x7ff0000000000001), UInt64(0x7ff0000000000001))
    check_point(UInt64(0x7ff8000000000000), UInt64(0x7ff8000000000000), UInt64(0x7ff8000000000000), UInt64(0x7ff8000000000000))
    check_point(UInt64(0x7ff8000000012345), UInt64(0x7ff8000000000000), UInt64(0x7ff8000000012345), UInt64(0x7ff8000000012345))
    check_point(UInt64(0x8000000000000000), UInt64(0x8000000000000000), UInt64(0x8000000000000000), UInt64(0x8000000000000000))
    check_point(UInt64(0x8000000000000001), UInt64(0xa990000000000000), UInt64(0xa990000000000000), UInt64(0xa990000000000000))
    check_point(UInt64(0x800fffffffffffff), UInt64(0xaaa428a2f98d728a), UInt64(0xaaa428a2f98d728a), UInt64(0xaaa428a2f98d728a))
    check_point(UInt64(0x8010000000000000), UInt64(0xaaa428a2f98d728b), UInt64(0xaaa428a2f98d728b), UInt64(0xaaa428a2f98d728b))
    check_point(UInt64(0xad2fffffffffffff), UInt64(0xb9b0000000000000), UInt64(0xb9b0000000000000), UInt64(0xb9b0000000000000))
    check_point(UInt64(0xad30000000000000), UInt64(0xb9b0000000000000), UInt64(0xb9b0000000000000), UInt64(0xb9b0000000000000))
    check_point(UInt64(0xad30000000000001), UInt64(0xb9b0000000000000), UInt64(0xb9b0000000000000), UInt64(0xb9b0000000000000))
    check_point(UInt64(0xbfefffffffffffff), UInt64(0xbff0000000000000), UInt64(0xbff0000000000000), UInt64(0xbff0000000000000))
    check_point(UInt64(0xbff0000000000000), UInt64(0xbff0000000000000), UInt64(0xbff0000000000000), UInt64(0xbff0000000000000))
    check_point(UInt64(0xbff0000000000001), UInt64(0xbff0000000000000), UInt64(0xbff0000000000000), UInt64(0xbff0000000000000))
    check_point(UInt64(0xbfffffffffffffff), UInt64(0xbff428a2f98d728b), UInt64(0xbff428a2f98d728b), UInt64(0xbff428a2f98d728b))
    check_point(UInt64(0xc000000000000000), UInt64(0xbff428a2f98d728b), UInt64(0xbff428a2f98d728b), UInt64(0xbff428a2f98d728b))
    check_point(UInt64(0xc000000000000001), UInt64(0xbff428a2f98d728b), UInt64(0xbff428a2f98d728b), UInt64(0xbff428a2f98d728b))
    check_point(UInt64(0xc01fffffffffffff), UInt64(0xc000000000000000), UInt64(0xc000000000000000), UInt64(0xc000000000000000))
    check_point(UInt64(0xc020000000000000), UInt64(0xc000000000000000), UInt64(0xc000000000000000), UInt64(0xc000000000000000))
    check_point(UInt64(0xc020000000000001), UInt64(0xc000000000000000), UInt64(0xc000000000000000), UInt64(0xc000000000000000))
    check_point(UInt64(0xc03affffffffffff), UInt64(0xc008000000000000), UInt64(0xc008000000000000), UInt64(0xc008000000000000))
    check_point(UInt64(0xc03b000000000000), UInt64(0xc008000000000000), UInt64(0xc008000000000000), UInt64(0xc008000000000000))
    check_point(UInt64(0xc03b000000000001), UInt64(0xc008000000000000), UInt64(0xc008000000000000), UInt64(0xc008000000000000))
    check_point(UInt64(0xf82fffffffffffff), UInt64(0xd2b0000000000000), UInt64(0xd2b0000000000000), UInt64(0xd2b0000000000000))
    check_point(UInt64(0xf830000000000000), UInt64(0xd2b0000000000000), UInt64(0xd2b0000000000000), UInt64(0xd2b0000000000000))
    check_point(UInt64(0xf830000000000001), UInt64(0xd2b0000000000000), UInt64(0xd2b0000000000000), UInt64(0xd2b0000000000000))
    check_point(UInt64(0xffefffffffffffff), UInt64(0xd54428a2f98d728b), UInt64(0xd54428a2f98d728b), UInt64(0xd54428a2f98d728b))
    check_point(UInt64(0xfff0000000000000), UInt64(0xfff0000000000000), UInt64(0xfff0000000000000), UInt64(0xfff0000000000000))
    check_point(UInt64(0xfff0000000000001), UInt64(0x7ff8000000000000), UInt64(0xfff0000000000001), UInt64(0xfff0000000000001))
    check_point(UInt64(0xfff8000000000000), UInt64(0x7ff8000000000000), UInt64(0xfff8000000000000), UInt64(0xfff8000000000000))
    check_point(UInt64(0xfff8000000012345), UInt64(0x7ff8000000000000), UInt64(0xfff8000000012345), UInt64(0xfff8000000012345))


def check_cube_neighbors() raises:
    var eight = bitcast[DType.uint64](Float64(8.0))
    var previous = Float64(0.0)
    for bits in [eight - 1, eight, eight + 1]:
        var x = bitcast[DType.float64](bits)
        var positive = scipy_special_cbrt(Noun(x)).as_float()
        var negative = scipy_special_cbrt(Noun(-x)).as_float()
        assert_true(positive >= previous)
        assert_equal(negative, -positive)
        previous = positive


def main() raises:
    check_cube_neighbors()
    check_registry()
    check_shapes()
    check_frozen()
