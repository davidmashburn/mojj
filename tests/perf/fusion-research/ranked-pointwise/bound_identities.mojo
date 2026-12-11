"""Literal specialization must preserve each eager operation's IEEE NaN behavior."""
from std.math import inf
from std.memory import bitcast
from std.sys import argv
from std.testing import assert_equal, assert_true
from mojj import Expr, Noun, numpy_absolute
from mojj.strings import _Verb


def bound[phrase: StringLiteral](y: Noun) raises:
    comptime Word = _Verb[phrase, Expr[phrase].ast.root]
    comptime assert Word.Region.supported
    var expected = Word.Implementation.monad(y)
    var got = Expr[phrase].monad(y)
    var after = Expr["numpy.absolute of (" + phrase + ")"].monad(y)
    var absolute = numpy_absolute(expected)
    assert_equal(got.dims(), expected.dims())
    assert_true(got.dtype == expected.dtype)
    for i in range(y.length()):
        var bits = bitcast[DType.uint64](got.float_values[i])
        var want = bitcast[DType.uint64](expected.float_values[i])
        assert_equal(bits, want, String(phrase))
        assert_equal(bitcast[DType.uint64](after.float_values[i]),
                     bitcast[DType.uint64](absolute.float_values[i]), String(phrase))


def both[op: StringLiteral, literal: StringLiteral](y: Noun) raises:
    bound[op + " bind " + literal](y)
    bound[literal + " bind " + op](y)


def main() raises:
    var snan = bitcast[DType.float64](UInt64(0x7ff0000000001234))
    var qnan = bitcast[DType.float64](UInt64(0x7ff8000000005678))
    var cases = [snan, -snan, qnan, -qnan, -0., 0., -1., 1., -5.e-324, 5.e-324,
                 Float64.MAX, -Float64.MAX, inf[DType.float64](), -inf[DType.float64](),
                 Float64("0.1" if len(argv()) else "0.2")]
    for n in [1, 2, 17, 64, 257]:
        var data = List[Float64](capacity=n)
        for i in range(n):
            data.append(cases[i % len(cases)])
        var y = Noun.from_owned_float64(data^)
        both["numpy.add", "0.0"](y)
        both["numpy.add", "_0.0"](y)
        both["numpy.subtract", "0.0"](y)
        both["numpy.subtract", "_0.0"](y)
        both["plus", "0.0"](y)
        both["plus", "_0.0"](y)
        both["numpy.multiply", "1.0"](y)
        both["numpy.multiply", "_1.0"](y)
        both["numpy.divide", "1.0"](y)
        both["numpy.divide", "_1.0"](y)
    print("bound identities matched eager Float64 bits")
