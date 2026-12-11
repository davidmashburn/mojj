"""Offline exact-binary-input softplus oracle replay (100/200-dp mpmath)."""

from std.collections import List
from std.math import isfinite, isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true
from mojj import Expr, Noun, Softplus, scipy_special_softplus
from mojj.numpy_unary import UnaryRegistry


def check_bits(actual: Float64, expected: UInt64) raises:
    var want = bitcast[DType.float64](expected)
    var bits = bitcast[DType.uint64](actual)
    if isnan(want):
        assert_true(isnan(actual))
    elif want == 0. or not isfinite(want):
        assert_equal(bits, expected)
    else:
        assert_true(isfinite(actual) and actual > 0.)
        assert_true(max(bits, expected) - min(bits, expected) <= 2)


def check_point(x: UInt64, expected: UInt64) raises:
    var value = bitcast[DType.float64](x)
    check_bits(Softplus.apply(value), expected)
    check_bits(scipy_special_softplus(Noun(value)).as_float(), expected)
    check_bits(Expr["scipy.special.softplus"].monad(Noun(value)).as_float(), expected)


def same(actual: Noun, expected: Noun) raises:
    assert_equal(actual.dims(), expected.dims())
    assert_true(actual.is_float64())
    for i in range(expected.length()):
        assert_equal(bitcast[DType.uint64](actual.at(i).as_float()),
                     bitcast[DType.uint64](expected.at(i).as_float()))


def check_shapes() raises:
    var lanes: List[Float64] = [-745., -0., 0., 1., 40., 710.]
    for dims in [List[Int]([6]), List[Int]([2, 3]), List[Int]([1, 2, 3])]:
        var values = Noun(lanes).with_shape(dims)
        var expected = List[Float64]()
        for x in lanes:
            expected.append(Softplus.apply(x))
        var want = Noun(expected).with_shape(dims)
        same(scipy_special_softplus(values), want)
        same(Expr["scipy.special.softplus"].monad(values), want)
        same(Expr["scipy.special.softplus of numpy.positive"].monad(values), want)
        var owned = scipy_special_softplus(values)
        owned.float_values[0] = 42.
        assert_equal(values.float_values[0], -745.)
    for dims in [List[Int]([0]), List[Int]([0, 3]), List[Int]([2, 0]), List[Int]([2, 0, 3])]:
        var empty = Noun(List[Float64]()).with_shape(dims)
        same(scipy_special_softplus(empty), empty)
        same(Expr["scipy.special.softplus"].monad(empty), empty)
        same(Expr["scipy.special.softplus of numpy.positive"].monad(empty), empty)
    for value in [Noun(1), Noun(List[Int]([1, 2]))]:
        with assert_raises(contains="Float64"):
            _ = scipy_special_softplus(value)
        with assert_raises(contains="Float64"):
            _ = Expr["scipy.special.softplus"].monad(value)
    with assert_raises(contains="scipy_special_softplus requires one argument"):
        _ = Expr["scipy.special.softplus"].dyad(Noun(1.), Noun(2.))
    comptime assert Expr["scipy.special.softplus axis 0"].ast.error != ""
    assert_equal(Softplus.describe(), "softplus")
    assert_equal(Expr["scipy.special.softplus"].describe(), "scipy.special.softplus")
    # Installed prepared programs serialize unary indices: append only.
    comptime assert UnaryRegistry.index("scipy_special_exprel") == 46
    comptime assert UnaryRegistry.index("scipy_special_softplus") == 47


def main() raises:
    check_shapes()
    # x = 0x0.0p+0
    check_point(0x0000000000000000, 0x3fe62e42fefa39ef)
    # x = -0x0.0p+0
    check_point(0x8000000000000000, 0x3fe62e42fefa39ef)
    # x = 0x0.0000000000001p-1022
    check_point(0x0000000000000001, 0x3fe62e42fefa39ef)
    # x = -0x0.0000000000001p-1022
    check_point(0x8000000000000001, 0x3fe62e42fefa39ef)
    # x = 0x1.0000000000000p-1022
    check_point(0x0010000000000000, 0x3fe62e42fefa39ef)
    # x = -0x1.0000000000000p-1022
    check_point(0x8010000000000000, 0x3fe62e42fefa39ef)
    # x = 0x1.fffffffffffffp+1023
    check_point(0x7fefffffffffffff, 0x7fefffffffffffff)
    # x = -0x1.fffffffffffffp+1023
    check_point(0xffefffffffffffff, 0x0000000000000000)
    # x = inf
    check_point(0x7ff0000000000000, 0x7ff0000000000000)
    # x = -inf
    check_point(0xfff0000000000000, 0x0000000000000000)
    # x = nan
    check_point(0x7ff8000000000000, 0x7ff8000000000000)
    # x = nan
    check_point(0x7ff8000000000001, 0x7ff8000000000000)
    # x = nan
    check_point(0xfff8000000000001, 0x7ff8000000000000)
    # x = nan
    check_point(0x7ff0000000000001, 0x7ff8000000000000)
    # x = nan
    check_point(0xfff0000000000001, 0x7ff8000000000000)
    # x = -0x1.0000000000000p+0
    check_point(0xbff0000000000000, 0x3fd40c7abfbec124)
    # x = 0x1.0000000000000p+0
    check_point(0x3ff0000000000000, 0x3ff5031eafefb049)
    # x = -0x1.0000000000000p+1
    check_point(0xc000000000000000, 0x3fc03f2d54301d49)
    # x = 0x1.0000000000000p+1
    check_point(0x4000000000000000, 0x400103f2d54301d5)
    # x = -0x1.0000000000000p-3
    check_point(0xbfc0000000000000, 0x3fe43e4055056374)
    # x = 0x1.0000000000000p-3
    check_point(0x3fc0000000000000, 0x3fe83e4055056374)
    # x = -0x1.5798ee2308c3ap-27
    check_point(0xbe45798ee2308c3a, 0x3fe62e42fc4b0813)
    # x = 0x1.5798ee2308c3ap-27
    check_point(0x3e45798ee2308c3a, 0x3fe62e4301a96bcc)
    # x = -0x1.0000000000000p+4
    check_point(0xc030000000000000, 0x3e7e355b9e6a20f7)
    # x = 0x1.0000000000000p+4
    check_point(0x4030000000000000, 0x4030000001e355ba)
    # x = -0x1.0000000000000p+5
    check_point(0xc040000000000000, 0x3d0c8464f7616435)
    # x = 0x1.0000000000000p+5
    check_point(0x4040000000000000, 0x4040000000000002)
    # x = -0x1.4000000000000p+5
    check_point(0xc044000000000000, 0x3c539792499b1a24)
    # x = 0x1.4000000000000p+5
    check_point(0x4044000000000000, 0x4044000000000000)
    # x = -0x1.5e00000000000p+9
    check_point(0xc085e00000000000, 0x00d14f2b0fb9307f)
    # x = 0x1.5e00000000000p+9
    check_point(0x4085e00000000000, 0x4085e00000000000)
    # x = -0x1.6300000000000p+9
    check_point(0xc086300000000000, 0x00033802fd28b3c3)
    # x = 0x1.6300000000000p+9
    check_point(0x4086300000000000, 0x4086300000000000)
    # x = -0x1.7400000000000p+9
    check_point(0xc087400000000000, 0x0000000000000002)
    # x = 0x1.7400000000000p+9
    check_point(0x4087400000000000, 0x4087400000000000)
    # x = -0x1.7480000000000p+9
    check_point(0xc087480000000000, 0x0000000000000001)
    # x = 0x1.7480000000000p+9
    check_point(0x4087480000000000, 0x4087480000000000)
    # x = -0x1.7500000000000p+9
    check_point(0xc087500000000000, 0x0000000000000000)
    # x = 0x1.7500000000000p+9
    check_point(0x4087500000000000, 0x4087500000000000)
    # x = -0x1.74910d52d3052p+9
    check_point(0xc0874910d52d3052, 0x0000000000000000)
    # x = -0x1.74910d52d3053p+9
    check_point(0xc0874910d52d3053, 0x0000000000000000)
    # x = -0x1.74910d52d3051p+9
    check_point(0xc0874910d52d3051, 0x0000000000000001)
    # x = -0x1.74910d52d3054p+9
    check_point(0xc0874910d52d3054, 0x0000000000000000)
    # x = -0x1.74910d52d3050p+9
    check_point(0xc0874910d52d3050, 0x0000000000000001)
    # x = -0x1.6232bdd7abcd2p+9
    check_point(0xc086232bdd7abcd2, 0x001000000000007c)
    # x = -0x1.6232bdd7abcd3p+9
    check_point(0xc086232bdd7abcd3, 0x000ffffffffffe7c)
    # x = -0x1.6232bdd7abcd1p+9
    check_point(0xc086232bdd7abcd1, 0x001000000000027c)
    # x = -0x1.6232bdd7abcd4p+9
    check_point(0xc086232bdd7abcd4, 0x000ffffffffffc7c)
    # x = -0x1.6232bdd7abcd0p+9
    check_point(0xc086232bdd7abcd0, 0x001000000000047c)
    # x = 0x1.0a2b23f3bab73p+5
    check_point(0x4040a2b23f3bab73, 0x4040a2b23f3bab74)
    # x = 0x1.0a2b23f3bab72p+5
    check_point(0x4040a2b23f3bab72, 0x4040a2b23f3bab73)
    # x = 0x1.0a2b23f3bab74p+5
    check_point(0x4040a2b23f3bab74, 0x4040a2b23f3bab74)
    # x = 0x1.0a2b23f3bab71p+5
    check_point(0x4040a2b23f3bab71, 0x4040a2b23f3bab72)
    # x = 0x1.0a2b23f3bab75p+5
    check_point(0x4040a2b23f3bab75, 0x4040a2b23f3bab75)
    # x = 0x1.0000000000000p-54
    check_point(0x3c90000000000000, 0x3fe62e42fefa39ef)
    # x = 0x1.fffffffffffffp-55
    check_point(0x3c8fffffffffffff, 0x3fe62e42fefa39ef)
    # x = 0x1.0000000000001p-54
    check_point(0x3c90000000000001, 0x3fe62e42fefa39ef)
    # x = 0x1.ffffffffffffep-55
    check_point(0x3c8ffffffffffffe, 0x3fe62e42fefa39ef)
    # x = 0x1.0000000000002p-54
    check_point(0x3c90000000000002, 0x3fe62e42fefa39ef)
    # x = -0x1.0000000000000p-54
    check_point(0xbc90000000000000, 0x3fe62e42fefa39ef)
    # x = -0x1.0000000000001p-54
    check_point(0xbc90000000000001, 0x3fe62e42fefa39ef)
    # x = -0x1.fffffffffffffp-55
    check_point(0xbc8fffffffffffff, 0x3fe62e42fefa39ef)
    # x = -0x1.0000000000002p-54
    check_point(0xbc90000000000002, 0x3fe62e42fefa39ef)
    # x = -0x1.ffffffffffffep-55
    check_point(0xbc8ffffffffffffe, 0x3fe62e42fefa39ef)
    print("softplus replay passed")
