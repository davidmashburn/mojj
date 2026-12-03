"""Offline i0 replay: frozen independent I0 oracle plus NumPy 2.5.5 and SciPy 1.18.0."""

from std.collections import List
from std.math import isfinite, isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true
from mojj import Expr, I0, Noun, numpy_i0, scipy_special_i0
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
        assert_true(abs(got / want - 1.0) <= 2.0e-15)


def check_point(x: UInt64, mathematical: UInt64, numpy: UInt64, scipy: UInt64) raises:
    var value = bitcast[DType.float64](x)
    var math_value = bitcast[DType.float64](mathematical)
    var check_math = isfinite(math_value) and isfinite(bitcast[DType.float64](numpy))
    for got in [
        I0.apply(value),
        numpy_i0(Noun(value)).as_float(),
        scipy_special_i0(Noun(value)).as_float(),
        Expr["numpy_i0"].monad(Noun(value)).as_float(),
        Expr["scipy_special_i0"].monad(Noun(value)).as_float(),
    ]:
        if value == 0.0:
            assert_equal(bitcast[DType.uint64](got), UInt64(0x3ff0000000000000))
        if check_math:
            check_value(got, mathematical, 8)
        check_value(got, numpy, 8)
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
        outputs.append(I0.apply(x))
    for dims in [List[Int]([6]), List[Int]([2, 3]), List[Int]([1, 2, 3])]:
        var values = Noun(lanes).with_shape(dims)
        var want = Noun(outputs).with_shape(dims)
        same(numpy_i0(values), want)
        same(scipy_special_i0(values), want)
        same(Expr["numpy_i0"].monad(values), want)
        same(Expr["scipy_special_i0"].monad(values), want)
        same(Expr["numpy_i0 of numpy_positive"].monad(values), want)
        same(Expr["scipy_special_i0 of numpy_positive"].monad(values), want)
        var owned = numpy_i0(values)
        owned.float_values[0] = 42.0
        assert_equal(values.float_values[0], 0.0)
    for dims in [List[Int]([0]), List[Int]([0, 3]), List[Int]([2, 0]), List[Int]([2, 0, 3])]:
        var empty = Noun(List[Float64]()).with_shape(dims)
        same(numpy_i0(empty), empty)
        same(scipy_special_i0(empty), empty)
    for value in [Noun(1), Noun(List[Int]([0, 1]))]:
        with assert_raises(contains="Float64"):
            _ = numpy_i0(value)
        with assert_raises(contains="Float64"):
            _ = scipy_special_i0(value)
    with assert_raises(contains="numpy_i0 requires one argument"):
        _ = Expr["numpy_i0"].dyad(Noun(0.25), Noun(0.75))
    with assert_raises(contains="scipy_special_i0 requires one argument"):
        _ = Expr["scipy_special_i0"].dyad(Noun(0.25), Noun(0.75))
    comptime assert Expr["numpy_i0 axis 0"].ast.error != ""
    comptime assert Expr["scipy_special_i0 axis 0"].ast.error != ""
    assert_equal(I0.describe(), "i0")
    assert_equal(Expr["numpy_i0"].describe(), "numpy_i0")
    assert_equal(Expr["scipy_special_i0"].describe(), "scipy_special_i0")
    assert_equal(Expr["numpy_i0 of numpy_positive"].describe(),
                 "compose_all(numpy_i0, numpy_positive)")
    assert_equal(Expr["scipy_special_i0 of numpy_positive"].describe(),
                 "compose_all(scipy_special_i0, numpy_positive)")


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




def main() raises:
    check_registry()
    check_shapes()
    check_point(0x0000000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000)
    check_point(0x8000000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000)
    check_point(0x0000000000000001, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000)
    check_point(0x8000000000000001, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000)
    check_point(0x000fffffffffffff, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000)
    check_point(0x800fffffffffffff, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000)
    check_point(0x0010000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000)
    check_point(0x8010000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000)
    check_point(0x3ca0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000)
    check_point(0xbca0000000000000, 0x3ff0000000000000, 0x3ff0000000000000, 0x3ff0000000000000)
    check_point(0x3d9c0bc0ff61fd8c, 0x3ff0000000000000, 0x3feffffffffffff9, 0x3feffffffffffffd)
    check_point(0xbd9c0bc0ff61fd8c, 0x3ff0000000000000, 0x3feffffffffffff9, 0x3feffffffffffffd)
    check_point(0x3fe0000000000000, 0x3ff104072392c800, 0x3ff104072392c7ff, 0x3ff104072392c800)
    check_point(0xbfe0000000000000, 0x3ff104072392c800, 0x3ff104072392c7ff, 0x3ff104072392c800)
    check_point(0x3ff0000000000000, 0x3ff441ce4b386c2d, 0x3ff441ce4b386c2c, 0x3ff441ce4b386c2c)
    check_point(0xbff0000000000000, 0x3ff441ce4b386c2d, 0x3ff441ce4b386c2c, 0x3ff441ce4b386c2c)
    check_point(0x4000000000000000, 0x40023c97380fce32, 0x40023c97380fce31, 0x40023c97380fce31)
    check_point(0xc000000000000000, 0x40023c97380fce32, 0x40023c97380fce31, 0x40023c97380fce31)
    check_point(0x4010000000000000, 0x40269a95839cbd73, 0x40269a95839cbd73, 0x40269a95839cbd73)
    check_point(0xc010000000000000, 0x40269a95839cbd73, 0x40269a95839cbd73, 0x40269a95839cbd73)
    check_point(0x401fffffffffffff, 0x407ab9069e3504f4, 0x407ab9069e3504f2, 0x407ab9069e3504f5)
    check_point(0xc01fffffffffffff, 0x407ab9069e3504f4, 0x407ab9069e3504f2, 0x407ab9069e3504f5)
    check_point(0x4020000000000000, 0x407ab9069e3504fa, 0x407ab9069e3504f9, 0x407ab9069e3504f9)
    check_point(0xc020000000000000, 0x407ab9069e3504fa, 0x407ab9069e3504f9, 0x407ab9069e3504f9)
    check_point(0x4020000000000001, 0x407ab9069e350506, 0x407ab9069e350506, 0x407ab9069e350506)
    check_point(0xc020000000000001, 0x407ab9069e350506, 0x407ab9069e350506, 0x407ab9069e350506)
    check_point(0x4024000000000000, 0x40a5ff6ee9ed23e4, 0x40a5ff6ee9ed23e3, 0x40a5ff6ee9ed23e3)
    check_point(0xc024000000000000, 0x40a5ff6ee9ed23e4, 0x40a5ff6ee9ed23e3, 0x40a5ff6ee9ed23e3)
    check_point(0x4030000000000000, 0x412b440c74b1f1aa, 0x412b440c74b1f1aa, 0x412b440c74b1f1aa)
    check_point(0xc030000000000000, 0x412b440c74b1f1aa, 0x412b440c74b1f1aa, 0x412b440c74b1f1aa)
    check_point(0x4040000000000000, 0x429456f06ea29b7e, 0x429456f06ea29b7d, 0x429456f06ea29b7d)
    check_point(0xc040000000000000, 0x429456f06ea29b7e, 0x429456f06ea29b7d, 0x429456f06ea29b7d)
    check_point(0x40862e42fefa39ef, 0x7f8eac3e9574aff4, 0x7f8eac3e9574aff3, 0x7f8eac3e9574aff3)
    check_point(0xc0862e42fefa39ef, 0x7f8eac3e9574aff4, 0x7f8eac3e9574aff3, 0x7f8eac3e9574aff3)
    check_point(0x4086300000000000, 0x7f930e3f9d367a0d, 0x7ff0000000000000, 0x7ff0000000000000)
    check_point(0xc086300000000000, 0x7f930e3f9d367a0d, 0x7ff0000000000000, 0x7ff0000000000000)
    check_point(0x40862e42fefa39f0, 0x7f8eac3e9574b3c9, 0x7ff0000000000000, 0x7ff0000000000000)
    check_point(0xc0862e42fefa39f0, 0x7f8eac3e9574b3c9, 0x7ff0000000000000, 0x7ff0000000000000)
    check_point(0x40864fe5304e83e4, 0x7feffffffffffd74, 0x7ff0000000000000, 0x7ff0000000000000)
    check_point(0xc0864fe5304e83e4, 0x7feffffffffffd74, 0x7ff0000000000000, 0x7ff0000000000000)
    check_point(0x40864fe5304e83e5, 0x7ff0000000000000, 0x7ff0000000000000, 0x7ff0000000000000)
    check_point(0xc0864fe5304e83e5, 0x7ff0000000000000, 0x7ff0000000000000, 0x7ff0000000000000)
    check_point(0x408f400000000000, 0x7ff0000000000000, 0x7ff0000000000000, 0x7ff0000000000000)
    check_point(0xc08f400000000000, 0x7ff0000000000000, 0x7ff0000000000000, 0x7ff0000000000000)
    check_point(0x54b249ad2594c37d, 0x7ff0000000000000, 0x7ff0000000000000, 0x7ff0000000000000)
    check_point(0xd4b249ad2594c37d, 0x7ff0000000000000, 0x7ff0000000000000, 0x7ff0000000000000)
    check_point(0x7fefffffffffffff, 0x7ff0000000000000, 0x7ff0000000000000, 0x7ff0000000000000)
    check_point(0xffefffffffffffff, 0x7ff0000000000000, 0x7ff0000000000000, 0x7ff0000000000000)
    check_point(0x7ff0000000000000, 0x7ff0000000000000, 0x7ff8000000000000, 0x7ff8000000000000)
    check_point(0xfff0000000000000, 0x7ff0000000000000, 0x7ff8000000000000, 0x7ff8000000000000)
    check_point(0x7ff0000000000001, 0x7ff8000000000000, 0x7ff8000000000001, 0x7ff8000000000001)
    print("Float64 i0 replay passed: 51 frozen lanes, registry indices 51 and 52, direct exp(abs(x))*I0e kernel")
