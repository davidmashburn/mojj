"""Offline i1 replay: frozen SciPy 1.18.0 results."""

from std.collections import List
from std.math import isfinite, isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true
from mojj import Expr, I1, Noun, scipy_special_i1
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
        assert_true(abs(got - want) <= 2.0e-15 * abs(want) + bitcast[DType.float64](UInt64(1)))


def check_point(x: UInt64, scipy: UInt64) raises:
    var value = bitcast[DType.float64](x)
    for got in [
        I1.apply(value),
        scipy_special_i1(Noun(value)).as_float(),
        Expr["scipy_special_i1"].monad(Noun(value)).as_float(),
    ]:
        check_value(got, scipy, 8)


def same(actual: Noun, expected: Noun) raises:
    assert_equal(actual.dims(), expected.dims())
    assert_true(actual.is_float64())
    for i in range(expected.length()):
        check_value(actual.at(i).as_float(),
                    bitcast[DType.uint64](expected.at(i).as_float()), 0)


def check_shapes() raises:
    var lanes: List[Float64] = [0.0, 0.25, 1.0, -1.0, 8.0, 710.0]
    var outputs = List[Float64]()
    for x in lanes:
        outputs.append(I1.apply(x))
    for dims in [List[Int]([6]), List[Int]([2, 3]), List[Int]([1, 2, 3])]:
        var values = Noun(lanes).with_shape(dims)
        var want = Noun(outputs).with_shape(dims)
        same(scipy_special_i1(values), want)
        same(Expr["scipy_special_i1"].monad(values), want)
        same(Expr["scipy_special_i1 of numpy_positive"].monad(values), want)
        var owned = scipy_special_i1(values)
        owned.float_values[0] = 42.0
        assert_equal(values.float_values[0], 0.0)
    for dims in [List[Int]([0]), List[Int]([0, 3]), List[Int]([2, 0]), List[Int]([2, 0, 3])]:
        var empty = Noun(List[Float64]()).with_shape(dims)
        same(scipy_special_i1(empty), empty)
    for value in [Noun(1), Noun(List[Int]([0, 1]))]:
        with assert_raises(contains="Float64"):
            _ = scipy_special_i1(value)
    with assert_raises(contains="scipy_special_i1 requires one argument"):
        _ = Expr["scipy_special_i1"].dyad(Noun(0.25), Noun(0.75))
    comptime assert Expr["scipy_special_i1 axis 0"].ast.error != ""
    assert_equal(I1.describe(), "i1")
    assert_equal(Expr["scipy_special_i1"].describe(), "scipy_special_i1")
    assert_equal(Expr["scipy_special_i1 of numpy_positive"].describe(),
                 "compose_all(scipy_special_i1, numpy_positive)")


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


def check_oracle(x: UInt64, mathematical: UInt64, scipy: UInt64) raises:
    # Assert the independent reference only where it already agrees with the
    # frozen SciPy lane within eight ULP. Divergent overflow rows stay in the
    # call list and follow the SciPy contract instead.
    var math_value = bitcast[DType.float64](mathematical)
    var scipy_value = bitcast[DType.float64](scipy)
    if not (isfinite(math_value) and isfinite(scipy_value) and (
            max(mathematical, scipy) - min(mathematical, scipy) <= 8)):
        return
    var value = bitcast[DType.float64](x)
    for got in [
        I1.apply(value),
        scipy_special_i1(Noun(value)).as_float(),
        Expr["scipy_special_i1"].monad(Noun(value)).as_float(),
    ]:
        check_value(got, mathematical, 8)


def check_mathematical_oracle() raises:
    check_oracle(0x0000000000000000, 0x0000000000000000, 0x0000000000000000)
    check_oracle(0x8000000000000000, 0x0000000000000000, 0x0000000000000000)
    check_oracle(0x0000000000000001, 0x0000000000000001, 0x0000000000000001)
    check_oracle(0x8000000000000001, 0x8000000000000001, 0x8000000000000001)
    check_oracle(0x0000000000000003, 0x0000000000000002, 0x0000000000000002)
    check_oracle(0x0000000000000005, 0x0000000000000003, 0x0000000000000003)
    check_oracle(0x001fffffffffffff, 0x0010000000000000, 0x0010000000000000)
    check_oracle(0x0020000000000000, 0x0010000000000000, 0x0010000000000001)
    check_oracle(0x401d54f1efe3cb77, 0x406aa97e6f59db0b, 0x406aa97e6f59db01)
    check_oracle(0x401fa86000000000, 0x40770d7966fe85e8, 0x40770d7966fe85de)
    check_oracle(0x4020000000000000, 0x4078fdf85e46607c, 0x4078fdf85e466079)
    check_oracle(0x4020000000000038, 0x4078fdf85e466311, 0x4078fdf85e466312)
    check_oracle(0x40862e42fefa39ee, 0x7f8ea6b608fac639, 0x7f8ea6b608fac639)
    check_oracle(0x40862e42fefa39ef, 0x7f8ea6b608faca0d, 0x7f8ea6b608faca0d)
    check_oracle(0x40862e42fefa39f0, 0x7f8ea6b608facde1, 0x7ff0000000000000)
    check_oracle(0x4086300000000000, 0x7f930acfd85a04ef, 0x7ff0000000000000)
    check_oracle(0x40864fe69ff9fec7, 0x7feffffffffffc38, 0x7ff0000000000000)
    check_oracle(0x40864fe69ff9fec8, 0x7ff0000000000000, 0x7ff0000000000000)
    check_oracle(0x40864fe69ff9fec9, 0x7ff0000000000000, 0x7ff0000000000000)
    check_oracle(0x4086500000000000, 0x7ff0000000000000, 0x7ff0000000000000)
    check_oracle(0x7fefffffffffffff, 0x7ff0000000000000, 0x7ff0000000000000)
    check_oracle(0xffefffffffffffff, 0xfff0000000000000, 0xfff0000000000000)
    check_oracle(0x7ff0000000000000, 0x7ff0000000000000, 0x7ff8000000000000)
    check_oracle(0xfff0000000000000, 0xfff0000000000000, 0xfff8000000000000)
    check_oracle(0x7ff800000000002a, 0x7ff8000000000000, 0x7ff800000000002a)


def main() raises:
    check_registry()
    check_shapes()
    check_mathematical_oracle()
    check_point(0x0000000000000000, 0x0000000000000000)
    check_point(0x8000000000000000, 0x0000000000000000)
    check_point(0x0000000000000001, 0x0000000000000001)
    check_point(0x8000000000000001, 0x8000000000000001)
    check_point(0x0000000000000003, 0x0000000000000002)
    check_point(0x0000000000000005, 0x0000000000000003)
    check_point(0x001fffffffffffff, 0x0010000000000000)
    check_point(0x0020000000000000, 0x0010000000000001)
    check_point(0x401d54f1efe3cb77, 0x406aa97e6f59db01)
    check_point(0x401fa86000000000, 0x40770d7966fe85de)
    check_point(0x4020000000000000, 0x4078fdf85e466079)
    check_point(0x4020000000000038, 0x4078fdf85e466312)
    check_point(0x40862e42fefa39ee, 0x7f8ea6b608fac639)
    check_point(0x40862e42fefa39ef, 0x7f8ea6b608faca0d)
    check_point(0x40862e42fefa39f0, 0x7ff0000000000000)
    check_point(0x4086300000000000, 0x7ff0000000000000)
    check_point(0x40864fe69ff9fec7, 0x7ff0000000000000)
    check_point(0x40864fe69ff9fec8, 0x7ff0000000000000)
    check_point(0x40864fe69ff9fec9, 0x7ff0000000000000)
    check_point(0x4086500000000000, 0x7ff0000000000000)
    check_point(0x7fefffffffffffff, 0x7ff0000000000000)
    check_point(0xffefffffffffffff, 0xfff0000000000000)
    check_point(0x7ff0000000000000, 0x7ff8000000000000)
    check_point(0xfff0000000000000, 0xfff8000000000000)
    check_point(0x7ff800000000002a, 0x7ff800000000002a)
    check_point(0x8000000000000003, 0x8000000000000002)
    check_point(0xc020000000000000, 0xc078fdf85e466079)
    check_point(0xc086300000000000, 0xfff0000000000000)
    check_point(0xc0862e42fefa39ef, 0xff8ea6b608faca0d)
    check_point(0x7ff0000000000001, 0x7ff8000000000001)
    print("Float64 i1 replay passed: 30 frozen SciPy lanes")
