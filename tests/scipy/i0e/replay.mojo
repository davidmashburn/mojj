"""Offline i0e replay: frozen high-precision oracle and SciPy 1.18.0."""

from std.collections import List
from std.math import isfinite, isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true
from mojj import Expr, I0e, Noun, scipy_special_i0e
from mojj.numpy_unary import UnaryRegistry
from mojj._i0e import _I0E_A, _I0E_B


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


def check_point(x: UInt64, mathematical: UInt64, scipy: UInt64) raises:
    var value = bitcast[DType.float64](x)
    for got in [I0e.apply(value), scipy_special_i0e(Noun(value)).as_float(),
                Expr["scipy.special.i0e"].monad(Noun(value)).as_float()]:
        if value == 0.0:
            assert_equal(bitcast[DType.uint64](got), UInt64(0x3ff0000000000000))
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
        outputs.append(I0e.apply(x))
    for dims in [List[Int]([6]), List[Int]([2, 3]), List[Int]([1, 2, 3])]:
        var values = Noun(lanes).with_shape(dims)
        var want = Noun(outputs).with_shape(dims)
        same(scipy_special_i0e(values), want)
        same(Expr["scipy.special.i0e"].monad(values), want)
        same(Expr["scipy.special.i0e of numpy.positive"].monad(values), want)
        var owned = scipy_special_i0e(values)
        owned.float_values[0] = 42.0
        assert_equal(values.float_values[0], 0.0)
    for dims in [List[Int]([0]), List[Int]([0, 3]), List[Int]([2, 0]), List[Int]([2, 0, 3])]:
        var empty = Noun(List[Float64]()).with_shape(dims)
        same(scipy_special_i0e(empty), empty)
        same(Expr["scipy.special.i0e"].monad(empty), empty)
        same(Expr["scipy.special.i0e of numpy.positive"].monad(empty), empty)
    for value in [Noun(1), Noun(List[Int]([0, 1]))]:
        with assert_raises(contains="Float64"):
            _ = scipy_special_i0e(value)
        with assert_raises(contains="Float64"):
            _ = Expr["scipy.special.i0e"].monad(value)
    with assert_raises(contains="scipy_special_i0e requires one argument"):
        _ = Expr["scipy.special.i0e"].dyad(Noun(0.25), Noun(0.75))
    comptime assert Expr["scipy.special.i0e axis 0"].ast.error != ""
    assert_equal(I0e.describe(), "i0e")
    assert_equal(Expr["scipy.special.i0e"].describe(), "scipy.special.i0e")
    assert_equal(Expr["scipy.special.i0e of numpy.positive"].describe(),
                 "compose_all(scipy.special.i0e, numpy.positive)")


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


def check_coefficients() raises:
    assert_equal(bitcast[DType.uint64](_I0E_A[0]), UInt64(0xbc545cb72134d0ef))
    assert_equal(bitcast[DType.uint64](_I0E_A[1]), UInt64(0x3c833362977da589))
    assert_equal(bitcast[DType.uint64](_I0E_A[2]), UInt64(0xbcb184eb721ebbb4))
    assert_equal(bitcast[DType.uint64](_I0E_A[3]), UInt64(0x3cdee6d893f65eba))
    assert_equal(bitcast[DType.uint64](_I0E_A[4]), UInt64(0xbd0a5022c297fbeb))
    assert_equal(bitcast[DType.uint64](_I0E_A[5]), UInt64(0x3d359b464b262627))
    assert_equal(bitcast[DType.uint64](_I0E_A[6]), UInt64(0xbd61164c62ee1af0))
    assert_equal(bitcast[DType.uint64](_I0E_A[7]), UInt64(0x3d89fe2fe19bd324))
    assert_equal(bitcast[DType.uint64](_I0E_A[8]), UInt64(0xbdb2fc957a946abc))
    assert_equal(bitcast[DType.uint64](_I0E_A[9]), UInt64(0x3dda98becc743c10))
    assert_equal(bitcast[DType.uint64](_I0E_A[10]), UInt64(0xbe01d4fe13ae9556))
    assert_equal(bitcast[DType.uint64](_I0E_A[11]), UInt64(0x3e26d903a454cb34))
    assert_equal(bitcast[DType.uint64](_I0E_A[12]), UInt64(0xbe4beaf68c0b30ab))
    assert_equal(bitcast[DType.uint64](_I0E_A[13]), UInt64(0x3e703b769d4d6435))
    assert_equal(bitcast[DType.uint64](_I0E_A[14]), UInt64(0xbe91ec638f227f8d))
    assert_equal(bitcast[DType.uint64](_I0E_A[15]), UInt64(0x3eb2bf24978cf4ac))
    assert_equal(bitcast[DType.uint64](_I0E_A[16]), UInt64(0xbed2866fcba56427))
    assert_equal(bitcast[DType.uint64](_I0E_A[17]), UInt64(0x3ef13f58be9a2859))
    assert_equal(bitcast[DType.uint64](_I0E_A[18]), UInt64(0xbf0e2b2659c41d5a))
    assert_equal(bitcast[DType.uint64](_I0E_A[19]), UInt64(0x3f28b51b74107cab))
    assert_equal(bitcast[DType.uint64](_I0E_A[20]), UInt64(0xbf42e2fd1f15eb52))
    assert_equal(bitcast[DType.uint64](_I0E_A[21]), UInt64(0x3f5adc758a12100e))
    assert_equal(bitcast[DType.uint64](_I0E_A[22]), UInt64(0xbf71b65e201aa849))
    assert_equal(bitcast[DType.uint64](_I0E_A[23]), UInt64(0x3f859961f3dde3dd))
    assert_equal(bitcast[DType.uint64](_I0E_A[24]), UInt64(0xbf984e9ef121b6f0))
    assert_equal(bitcast[DType.uint64](_I0E_A[25]), UInt64(0x3fa93e8acea8a32d))
    assert_equal(bitcast[DType.uint64](_I0E_A[26]), UInt64(0xbfb84b70342d06ea))
    assert_equal(bitcast[DType.uint64](_I0E_A[27]), UInt64(0x3fc5f7ac77ac88c0))
    assert_equal(bitcast[DType.uint64](_I0E_A[28]), UInt64(0xbfd37febc057cd8d))
    assert_equal(bitcast[DType.uint64](_I0E_A[29]), UInt64(0x3fe5a84e9035a22a))
    assert_equal(bitcast[DType.uint64](_I0E_B[0]), UInt64(0xbc60adb754ca8b19))
    assert_equal(bitcast[DType.uint64](_I0E_B[1]), UInt64(0xbc5646da66119130))
    assert_equal(bitcast[DType.uint64](_I0E_B[2]), UInt64(0x3c89be1812d98421))
    assert_equal(bitcast[DType.uint64](_I0E_B[3]), UInt64(0x3c83f3dd076041cd))
    assert_equal(bitcast[DType.uint64](_I0E_B[4]), UInt64(0xbcb4600babd21fe4))
    assert_equal(bitcast[DType.uint64](_I0E_B[5]), UInt64(0xbcb8aee7d908de38))
    assert_equal(bitcast[DType.uint64](_I0E_B[6]), UInt64(0x3cdfee7da3eafb1f))
    assert_equal(bitcast[DType.uint64](_I0E_B[7]), UInt64(0x3cf12a919094e6d7))
    assert_equal(bitcast[DType.uint64](_I0E_B[8]), UInt64(0xbd0583fe7e65629a))
    assert_equal(bitcast[DType.uint64](_I0E_B[9]), UInt64(0xbd275d99cf68bb32))
    assert_equal(bitcast[DType.uint64](_I0E_B[10]), UInt64(0x3d1156ff0d5fc545))
    assert_equal(bitcast[DType.uint64](_I0E_B[11]), UInt64(0x3d5b1c8c6b83c073))
    assert_equal(bitcast[DType.uint64](_I0E_B[12]), UInt64(0x3d694347fa268cec))
    assert_equal(bitcast[DType.uint64](_I0E_B[13]), UInt64(0xbd7f904303178d66))
    assert_equal(bitcast[DType.uint64](_I0E_B[14]), UInt64(0xbdad0fd7357e7bf2))
    assert_equal(bitcast[DType.uint64](_I0E_B[15]), UInt64(0xbdc1511d08397425))
    assert_equal(bitcast[DType.uint64](_I0E_B[16]), UInt64(0x3daa24feabe8004f))
    assert_equal(bitcast[DType.uint64](_I0E_B[17]), UInt64(0x3e00f9ccc0f46f75))
    assert_equal(bitcast[DType.uint64](_I0E_B[18]), UInt64(0x3e2d2c64a9225b87))
    assert_equal(bitcast[DType.uint64](_I0E_B[19]), UInt64(0x3e58569280d6d56d))
    assert_equal(bitcast[DType.uint64](_I0E_B[20]), UInt64(0x3e8b8007d9cd616e))
    assert_equal(bitcast[DType.uint64](_I0E_B[21]), UInt64(0x3ec8412bc101c586))
    assert_equal(bitcast[DType.uint64](_I0E_B[22]), UInt64(0x3f120fa378999e52))
    assert_equal(bitcast[DType.uint64](_I0E_B[23]), UInt64(0x3f6b998ca2e59049))
    assert_equal(bitcast[DType.uint64](_I0E_B[24]), UInt64(0x3fe9be62aca809cb))


def main() raises:
    check_registry()
    check_coefficients()
    check_shapes()
    check_point(0x0000000000000000, 0x3ff0000000000000, 0x3ff0000000000000)
    check_point(0x8000000000000000, 0x3ff0000000000000, 0x3ff0000000000000)
    check_point(0x0000000000000001, 0x3ff0000000000000, 0x3ff0000000000000)
    check_point(0x8000000000000001, 0x3ff0000000000000, 0x3ff0000000000000)
    check_point(0x000fffffffffffff, 0x3ff0000000000000, 0x3ff0000000000000)
    check_point(0x800fffffffffffff, 0x3ff0000000000000, 0x3ff0000000000000)
    check_point(0x0010000000000000, 0x3ff0000000000000, 0x3ff0000000000000)
    check_point(0x8010000000000000, 0x3ff0000000000000, 0x3ff0000000000000)
    check_point(0x3ca0000000000000, 0x3fefffffffffffff, 0x3ff0000000000000)
    check_point(0xbca0000000000000, 0x3fefffffffffffff, 0x3ff0000000000000)
    check_point(0x3d9c0bc0ff61fd8c, 0x3fefffffffff1fa2, 0x3fefffffffff1f9f)
    check_point(0xbd9c0bc0ff61fd8c, 0x3fefffffffff1fa2, 0x3fefffffffff1f9f)
    check_point(0x3e47bdffb5977e5d, 0x3feffffffa108013, 0x3feffffffa108014)
    check_point(0xbe47bdffb5977e5d, 0x3feffffffa108013, 0x3feffffffa108014)
    check_point(0x3fc0000000000000, 0x3fec59ae9f35d698, 0x3fec59ae9f35d698)
    check_point(0xbfc0000000000000, 0x3fec59ae9f35d698, 0x3fec59ae9f35d698)
    check_point(0x3fe0000000000000, 0x3fe4a42101eb0f47, 0x3fe4a42101eb0f47)
    check_point(0xbfe0000000000000, 0x3fe4a42101eb0f47, 0x3fe4a42101eb0f47)
    check_point(0x3ff0000000000000, 0x3fddcf01629a660e, 0x3fddcf01629a660e)
    check_point(0xbff0000000000000, 0x3fddcf01629a660e, 0x3fddcf01629a660e)
    check_point(0x4000000000000000, 0x3fd3be99b0fa5b87, 0x3fd3be99b0fa5b86)
    check_point(0xc000000000000000, 0x3fd3be99b0fa5b87, 0x3fd3be99b0fa5b86)
    check_point(0x4010000000000000, 0x3fca7f09f8eedf5a, 0x3fca7f09f8eedf5b)
    check_point(0xc010000000000000, 0x3fca7f09f8eedf5a, 0x3fca7f09f8eedf5b)
    check_point(0x401fffffffffffff, 0x3fc25bf8fe241e6b, 0x3fc25bf8fe241e6c)
    check_point(0xc01fffffffffffff, 0x3fc25bf8fe241e6b, 0x3fc25bf8fe241e6c)
    check_point(0x4020000000000000, 0x3fc25bf8fe241e6b, 0x3fc25bf8fe241e6a)
    check_point(0xc020000000000000, 0x3fc25bf8fe241e6b, 0x3fc25bf8fe241e6a)
    check_point(0x4020000000000001, 0x3fc25bf8fe241e6a, 0x3fc25bf8fe241e6a)
    check_point(0xc020000000000001, 0x3fc25bf8fe241e6a, 0x3fc25bf8fe241e6a)
    check_point(0x4024000000000000, 0x3fc05cd7c13a4cc0, 0x3fc05cd7c13a4cc0)
    check_point(0xc024000000000000, 0x3fc05cd7c13a4cc0, 0x3fc05cd7c13a4cc0)
    check_point(0x4030000000000000, 0x3fb9bd428ad249a5, 0x3fb9bd428ad249a5)
    check_point(0xc030000000000000, 0x3fb9bd428ad249a5, 0x3fb9bd428ad249a5)
    check_point(0x4040000000000000, 0x3fb220392d82f7bc, 0x3fb220392d82f7bc)
    check_point(0xc040000000000000, 0x3fb220392d82f7bc, 0x3fb220392d82f7bc)
    check_point(0x40591786ccd057f9, 0x3fa469f808d6f3ab, 0x3fa469f808d6f3aa)
    check_point(0xc0591786ccd057f9, 0x3fa469f808d6f3ab, 0x3fa469f808d6f3aa)
    check_point(0x4086283000000000, 0x3f8eb072ff96e040, 0x3f8eb072ff96e03f)
    check_point(0xc086283000000000, 0x3f8eb072ff96e040, 0x3f8eb072ff96e03f)
    check_point(0x40862e42fefa39ef, 0x3f8eac3e9574b0c1, 0x3f8eac3e9574b0c1)
    check_point(0xc0862e42fefa39ef, 0x3f8eac3e9574b0c1, 0x3f8eac3e9574b0c1)
    check_point(0x4086300000000000, 0x3f8eab0adb518689, 0x3f8eab0adb518689)
    check_point(0xc086300000000000, 0x3f8eab0adb518689, 0x3f8eab0adb518689)
    check_point(0x408f400000000000, 0x3f89d71158fd95e8, 0x3f89d71158fd95e8)
    check_point(0xc08f400000000000, 0x3f89d71158fd95e8, 0x3f89d71158fd95e8)
    check_point(0x40c3e4db8c51622b, 0x3f7030f3ce6a74f4, 0x3f7030f3ce6a74f3)
    check_point(0xc0c3e4db8c51622b, 0x3f7030f3ce6a74f4, 0x3f7030f3ce6a74f3)
    check_point(0x40f9ed618db1fb04, 0x3f540eaa3d5aa6ab, 0x3f540eaa3d5aa6ac)
    check_point(0xc0f9ed618db1fb04, 0x3f540eaa3d5aa6ab, 0x3f540eaa3d5aa6ac)
    check_point(0x4205329ac3c984ed, 0x3ecf5ed6a4a4e145, 0x3ecf5ed6a4a4e146)
    check_point(0xc205329ac3c984ed, 0x3ecf5ed6a4a4e145, 0x3ecf5ed6a4a4e146)
    check_point(0x54b249ad2594c37d, 0x3577e1c5cce67ae1, 0x3577e1c5cce67ae0)
    check_point(0xd4b249ad2594c37d, 0x3577e1c5cce67ae1, 0x3577e1c5cce67ae0)
    check_point(0x7fe1ccf385ebc8a0, 0x1fe11dda54905d54, 0x1fe11dda54905d54)
    check_point(0xffe1ccf385ebc8a0, 0x1fe11dda54905d54, 0x1fe11dda54905d54)
    check_point(0x7fefffffffffffff, 0x1fd9884533d43651, 0x1fd9884533d43652)
    check_point(0xffefffffffffffff, 0x1fd9884533d43651, 0x1fd9884533d43652)
    check_point(0x7ff0000000000000, 0x0000000000000000, 0x0000000000000000)
    check_point(0xfff0000000000000, 0x0000000000000000, 0x0000000000000000)
    check_point(0x7ff8000000000000, 0x7ff8000000000000, 0xfff8000000000000)
    check_point(0xfff8000000000000, 0x7ff8000000000000, 0x7ff8000000000000)
    check_point(0x7ff0000000000001, 0x7ff8000000000000, 0xfff8000000000001)
    check_point(0xfff0000000000001, 0x7ff8000000000000, 0x7ff8000000000001)
    print("Float64 i0e replay passed: 64 frozen lanes, registry indices 0 through 49, 55 coefficients and mapping contracts")
