"""Public Expr vector composition agrees with separately evaluated scientific words."""
from std.math import inf
from std.memory import bitcast
from std.sys import argv
from std.testing import assert_equal, assert_raises, assert_true
from mojj import (
    Expr, Noun, numpy_absolute, numpy_add, numpy_cos, numpy_diff, numpy_divide, numpy_multiply, numpy_sin, numpy_sqrt,
    numpy_subtract, numpy_sum,
)
from mojj.numpy_unary import UnaryRegistry
from mojj.strings import _Verb


def same(got: Noun, want: Noun) raises:
    assert_equal(got.dims(), want.dims())
    assert_true(got.dtype == want.dtype)
    for i in range(want.length()):
        var a = got.at(i).as_float()
        var b = want.at(i).as_float()
        assert_equal(bitcast[DType.uint64](a), bitcast[DType.uint64](b))


def word[name: StringLiteral](x: Noun) raises:
    comptime source = name + " of (numpy_multiply bind 1.0)"
    comptime R = _Verb[source, Expr[source].ast.root].Region
    comptime assert R.supported and len(R.stages) == 2
    var got = Expr[source].monad(x)
    var expected = UnaryRegistry.run(UnaryRegistry.index(String(name)), numpy_multiply(x, Noun(1.)))
    same(got, expected)
    same(numpy_sum(got), numpy_sum(expected))
    var y = UnaryRegistry.run(UnaryRegistry.index(String(name)), x)
    same(Expr["numpy_diff of " + name].monad(x), numpy_diff(y))
    same(Expr["numpy_diff of (numpy_diff of " + name + ")"].monad(x),
         numpy_diff(numpy_diff(y)))


comptime differences = "numpy_diff axis _1 of ((1.75 bind numpy_divide) of ((behead minus curtail) of numpy_sin))"
comptime total = "numpy_sum of (" + differences + ")"


def differences_reference(x: Noun) raises -> Noun:
    return numpy_diff(numpy_divide(Noun(1.75), numpy_diff(numpy_sin(x))), -1)


def main() raises:
    var special = Noun(List[Float64]([
        -0., 0., -1., 1., 5e-324, -5e-324, -710., 710., inf[DType.float64](),
        -inf[DType.float64](), bitcast[DType.float64](UInt64(0xfff8000000005678)),
        bitcast[DType.float64](UInt64(0x7ff8000000000021)),
    ]))
    word["numpy_exp"](special)
    word["numpy_log"](special)
    word["numpy_expm1"](special)
    word["numpy_log1p"](special)
    word["numpy_sqrt"](special)
    word["numpy_absolute"](special)
    word["numpy_sin"](special)
    word["numpy_cos"](special)
    word["numpy_tanh"](special)
    word["scipy_special_expit"](special)
    word["scipy_special_erf"](special)
    word["scipy_special_erfc"](special)
    word["scipy_special_log_expit"](special)
    word["scipy_special_ndtr"](special)
    word["scipy_special_entr"](special)
    word["scipy_special_exprel"](special)
    word["scipy_special_softplus"](special)
    word["scipy_special_logit"](special)
    word["scipy_special_cbrt"](special)
    word["scipy_special_log1p"](special)
    comptime R = _Verb[differences, Expr[differences].ast.root].Region
    comptime assert R.supported and R.differences == 2 and R.uses_rolling
    comptime cheap = "numpy_diff of (numpy_diff of numpy_absolute)"
    comptime assert not _Verb[cheap, Expr[cheap].ast.root].Region.uses_rolling
    comptime late = "numpy_sin of numpy_diff"
    comptime assert not _Verb[late, Expr[late].ast.root].Region.uses_rolling
    same(Expr[differences].monad(special), differences_reference(special))
    for n in [0, 1, 2, 3, 8, 127, 128, 129, 257]:
        var data = List[Float64](capacity=n)
        for i in range(n):
            data.append(Float64((i * 57) % 101 - 41) / 9.)
        var y = Noun.from_owned_float64(data^)
        var expected = differences_reference(y)
        same(Expr[differences].monad(y), expected)
        same(Expr[total].monad(y), numpy_sum(expected))
        same(Expr["numpy_diff of (numpy_diff of (numpy_diff of numpy_sin))"].monad(y),
             numpy_diff(numpy_diff(numpy_diff(numpy_sin(y)))))

    # A runtime input at vector and tail positions exposes contraction in default builds.
    var tenths = Noun(List[Float64](length=257, fill=Float64("0.1" if len(argv()) else "0.2")))
    var separate = numpy_subtract(numpy_multiply(Noun(10.), tenths), Noun(1.))
    same(separate, Noun(List[Float64](length=257, fill=0.0)))
    same(Expr["(numpy_subtract bind 1.0) of (10.0 bind numpy_multiply)"].monad(tenths), separate)
    same(Expr["numpy_sin of (numpy_multiply bind 10.0)"].monad(tenths),
         numpy_sin(numpy_multiply(tenths, Noun(10.))))

    comptime assert Expr["numpy_sin axis 0"].ast.error != ""
    var nan1 = bitcast[DType.float64](UInt64(0x7ff8000000000011))
    var nan2 = bitcast[DType.float64](UInt64(0xfff8000000000042))
    for a in [nan1, nan2, inf[DType.float64](), -0.0]:
        for b in [nan2, nan1, -inf[DType.float64](), 0.0]:
            var x = Noun(List[Float64]([a, b, a, b, a]))
            same(Expr["numpy_diff of (numpy_diff of numpy_sin)"].monad(x),
                 numpy_diff(numpy_diff(numpy_sin(x))))

    # glibc cos preserves a NaN sign. Folding cos(abs(x)) into cos(x)
    # removes the eager sign clear on Linux x86_64.
    var witness = bitcast[DType.float64](UInt64(0xfff8000000000000) + UInt64(len(argv())))
    var signed = Noun(List[Float64]([witness, -3.]))
    same(Expr["numpy_cos of (numpy_absolute of numpy_sin)"].monad(signed),
         numpy_cos(numpy_absolute(numpy_sin(signed))))

    # Straight maps preserve every eager bit across empty, short and odd tails.
    for n in [0, 1, 2, 63, 64, 65, 257]:
        var values = List[Float64](capacity=n)
        for i in range(n):
            values.append(special.float_values[i % len(special.float_values)])
        var y = Noun.from_owned_float64(values^)
        same(Expr["numpy_cos of (numpy_absolute of numpy_sin)"].monad(y),
             numpy_cos(numpy_absolute(numpy_sin(y))))
        same(Expr["numpy_absolute of (numpy_sqrt of numpy_absolute)"].monad(y),
             numpy_absolute(numpy_sqrt(numpy_absolute(y))))

    comptime wrong_axis = "numpy_diff axis 1 of numpy_sin"
    comptime assert not _Verb[wrong_axis, Expr[wrong_axis].ast.root].Region.supported
    with assert_raises(contains="axis out of range"):
        _ = Expr[wrong_axis].monad(tenths)
    with assert_raises(contains="require Float64"):
        _ = Expr[differences].monad(Noun(List[Int]([1, 2])))
    with assert_raises(contains="require Float64"):
        _ = Expr["(1 bind numpy_add) of numpy_sin"].monad(tenths)
    var malformed = special.copy()
    malformed._dimensions.append(12)
    assert_true(not R.accepts(malformed))
    with assert_raises(contains="malformed Float64 noun shape"):
        _ = Expr[differences].monad(malformed)
    malformed = special.copy()
    malformed.bool_values.append(True)
    with assert_raises(contains="malformed Float64 noun storage"):
        _ = Expr[differences].monad(malformed)

    var matrix = special.with_shape([3, 4])
    same(Expr[wrong_axis].monad(matrix), numpy_diff(numpy_sin(matrix), 1))
    same(Expr["numpy_sin of (numpy_add bind 1.0)"].monad(Noun(-1.)),
         numpy_sin(numpy_add(Noun(-1.), Noun(1.))))
    with assert_raises(contains="requires one argument"):
        _ = Expr["numpy_sin"].dyad(Noun(1.), Noun(2.))
