"""Check the compiled whole-noun reduction against the eager implementation."""
from std.math import inf
from std.memory import bitcast
from std.testing import assert_equal, assert_true
from mojj import Expr, Noun
from mojj._mapped_numpy_sum import _supports_mapped_numpy_sum
from mojj.strings import _Verb


@no_inline
def evaluate[phrase: StringLiteral, compiled: Bool](y: Noun) raises -> Float64:
    comptime ast = Expr[phrase].ast
    comptime if compiled:
        return Expr[phrase].monad(y).as_float()
    else:
        return _Verb[phrase, ast.root].Implementation.monad(y).as_float()


def check[phrase: StringLiteral](y: Noun) raises:
    var eager = evaluate[phrase, False](y)
    var compiled = evaluate[phrase, True](y)
    assert_equal(bitcast[DType.uint64](compiled), bitcast[DType.uint64](eager), String(phrase))


def check_rejection[phrase: StringLiteral](invalid: Noun) raises:
    var rejected = String()
    try:
        _ = evaluate[phrase, False](invalid)
    except err:
        rejected = String(err)
    assert_true(rejected != "")
    try:
        _ = evaluate[phrase, True](invalid)
    except err:
        assert_equal(rejected, String(err))
        return
    raise Error("expected rejection")


def check_integral(y: Noun, expected: Int) raises:
    comptime phrase = "numpy.sum of numpy.absolute"
    comptime ast = Expr[phrase].ast
    # as_float would hide an unintended conversion or rounding above 2**53.
    assert_equal(_Verb[phrase, ast.root].Implementation.monad(y).as_int(), expected)
    assert_equal(Expr[phrase].monad(y).as_int(), expected)
    check_rejection["numpy.mean of numpy.absolute"](y)


def replay[phrase: StringLiteral](seed: Int) raises:
    var bad_floats: List[Float64] = [1., 2.]
    var broken = Noun(bad_floats^)
    broken.rank = -1
    check_rejection[phrase](broken)
    var a = bitcast[DType.float64](UInt64(0xfff8000000001234))
    var b = bitcast[DType.float64](UInt64(0x7ff0000000009876))
    var special: List[Float64] = [
        -0., 0., 5e-324, -5e-324, 1., -1., 1e308, -1.e308,
        inf[DType.float64](), -inf[DType.float64](), a, b,
    ]
    for x in special:
        check[phrase](Noun(x))
    for n in [0, 1, 2, 7, 8, 9, 16, 17, 127, 128, 129, 255, 257, 8191, 8192, 8193]:
        var data = List[Float64](capacity=n)
        for i in range(n):
            data.append(special[(i*5 + seed) % len(special)])
        var y = Noun.from_owned_float64(data^)
        check[phrase](y)
        check[phrase](y.with_shape([1, n, 1]))
    # These NaNs coincide after absolute and quieting, including the last
    # atom of an eight-lane block and the scalar remainder.
    var payload: UInt64 = 0x7ff0000000004321
    for second in [payload | (UInt64(1) << 63), payload | (UInt64(1) << 51), payload + 1]:
        for offset in [1, 7, 8, 16, 128]:
            var data = List[Float64](length=129, fill=1.)
            data[0] = bitcast[DType.float64](payload)
            data[offset] = bitcast[DType.float64](second)
            check[phrase](Noun.from_owned_float64(data^))
    var bits = UInt64(7849324 + seed)
    for n in [2, 7, 8, 11, 16, 33, 121, 128, 129, 251, 513, 8190, 8192, 8193]:
        for variant in range(12):
            var data = List[Float64](capacity=n)
            for i in range(n):
                bits = bits * 6364136223846793005 + 1442695040888963407
                if variant % 3 == 0:
                    data.append(bitcast[DType.float64](bits))
                elif variant % 3 == 1:
                    data.append(special[Int(bits >> 56) % len(special)])
                else:
                    data.append(Float64(Int(bits >> 54) - 499) / 512.)
            var y = Noun.from_owned_float64(data^)
            check[phrase](y.with_shape([1, 1, n, 1]))


def selected[phrase: StringLiteral]() -> Bool:
    comptime ast = Expr[phrase].ast
    comptime matched = _supports_mapped_numpy_sum(ast, ast.root)
    return matched


def main() raises:
    assert_true(selected["numpy.sum of numpy.absolute"]())
    assert_true(selected["numpy.mean of numpy.absolute"]())
    assert_true(selected["numpy.sum @: numpy.absolute"]())
    assert_true(not selected["numpy.sum atop numpy.absolute"]())
    assert_true(not selected["numpy.prod of numpy.absolute"]())
    assert_true(not selected["numpy.sum axis 0 of numpy.absolute"]())
    assert_true(not selected["numpy.sum of numpy.sin"]())
    assert_true(not selected["numpy.absolute"]())
    assert_equal(Expr["(numpy.sum of numpy.absolute) _3.0 0.0 2.0"].value().as_float(), 5.)
    assert_equal(Expr["(numpy.mean of numpy.absolute) _3.0 1.0"].value().as_float(), 2.)
    var ints: List[Int] = [-9007199254740993, 2, -4]
    var bools: List[Bool] = [True, False]
    check_integral(Noun(Int(-1)), 1)
    check_integral(Noun(ints^), 9007199254740999)
    check_integral(Noun(bools^), 1)
    check_integral(Noun(List[Int]()), 0)
    check_integral(Noun(List[Bool]()).with_shape([2, 0, 3]), 0)
    for seed in [117, 261, 501]:
        replay["numpy.sum of numpy.absolute"](seed)
        replay["numpy.mean of numpy.absolute"](seed)
