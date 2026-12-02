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


def replay[phrase: StringLiteral](seed: Int) raises:
    var bad_floats: List[Float64] = [1., 2.]
    var ints: List[Int] = [1, 2, 3]
    var bools: List[Bool] = [True, False]
    var broken = Noun(bad_floats^)
    broken.rank = -1
    for invalid in [Noun(Int(1)), Noun(ints^), Noun(bools^), broken^]:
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
            continue
        raise Error("expected dtype rejection")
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
    assert_true(selected["numpy_sum of numpy_absolute"]())
    assert_true(selected["numpy_mean of numpy_absolute"]())
    assert_true(selected["numpy_sum @: numpy_absolute"]())
    assert_true(not selected["numpy_sum atop numpy_absolute"]())
    assert_true(not selected["numpy_prod of numpy_absolute"]())
    assert_true(not selected["numpy_sum axis 0 of numpy_absolute"]())
    assert_true(not selected["numpy_sum of numpy_sin"]())
    assert_true(not selected["numpy_absolute"]())
    assert_equal(Expr["(numpy_sum of numpy_absolute) _3.0 0.0 2.0"].value().as_float(), 5.)
    assert_equal(Expr["(numpy_mean of numpy_absolute) _3.0 1.0"].value().as_float(), 2.)
    for seed in [117, 261, 501]:
        replay["numpy_sum of numpy_absolute"](seed)
        replay["numpy_mean of numpy_absolute"](seed)
