"""Bit-exact decimal input through both the runtime parser and public Expr."""
from std.memory import bitcast
from std.testing import assert_equal, assert_true
from mojj import Expr
from mojj._syntax import NumberKind, parse


def _real[source: StringLiteral](expected: UInt64) raises:
    var ast = parse(String(source))
    assert_equal(ast.error, "")
    assert_true(ast.numbers[0].kind == NumberKind.REAL)
    assert_equal(bitcast[DType.uint64](ast.numbers[0].real), expected)
    assert_equal(bitcast[DType.uint64](Expr[source].value().as_float()), expected)


def test_numeric_literals() raises:
    _real["1.75"](0x3ffc000000000000)
    assert_equal(Expr["(numpy_add bind 1.75)"].apply(0.), 1.75)
    _real[".125"](0x3fc0000000000000)
    _real["0."](0)
    _real["_0."](0x8000000000000000)
    _real["_0e308"](0x8000000000000000)
    _real["1E_2"](0x3f847ae147ae147b)
    _real["1e+23"](0x44b52d02c7e14af6)
    _real["_866.e69"](0xcedf5e6e6abdb198)
    _real["_9223372036854775809."](0xc3e0000000000000)

    # Exact ties with even neighbors on the lower and upper side, plus the
    # two decimals a single final digit away from the first tie.
    _real["1.00000000000000011102230246251565404236316680908203124"](0x3ff0000000000000)
    _real["1.00000000000000011102230246251565404236316680908203125"](0x3ff0000000000000)
    _real["1.00000000000000011102230246251565404236316680908203126"](0x3ff0000000000001)
    _real["12473239883890067.0"](0x4346282c3c3d1eca)
    _real["4503599627370497.5"](0x4330000000000002)

    _real["0.000000000000000247032822920623272e-308"](0)
    _real["0.000000000000000247032822920623273e-308"](1)
    _real["2.2250738585072011e-308"](0x000fffffffffffff)
    _real["2.2250738585072012e-308"](0x0010000000000000)
    _real["1.7976931348623158e308"](0x7fefffffffffffff)
    _real["_"](0x7ff0000000000000)
    _real["__"](0xfff0000000000000)

    var integers = parse("0 _0 1 _1 9223372036854775807 _9223372036854775808")
    assert_equal(integers.error, "")
    for i in range(3):
        assert_true(integers.numbers[i].kind == NumberKind.BOOLEAN)
    for i in range(3, 6):
        assert_true(integers.numbers[i].kind == NumberKind.INTEGER)
    assert_equal(integers.numbers[4].integer, Int.MAX)
    assert_equal(integers.numbers[5].integer, Int.MIN)


def main() raises:
    test_numeric_literals()
