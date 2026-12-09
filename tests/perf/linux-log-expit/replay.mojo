"""Check whole-array log_expit reductions against the eager implementation."""
from std.math import inf
from std.memory import bitcast
from std.sys import argv
from mojj import numpy_sum, numpy_mean
from std.testing import assert_equal, assert_true
from mojj import Expr, Noun, scipy_special_log_expit
from mojj._mapped_numpy_sum import _supports_mapped_numpy_sum, _mapped_numpy_sum_kernel
from mojj.scipy_special import LogExpit
from mojj.strings import _Verb
from mojj._syntax import Kind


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
    var mapped = scipy_special_log_expit(y)
    comptime ast = Expr[phrase].ast
    comptime consumer = ast.nodes[ast.nodes[ast.root].a]
    comptime if consumer.kind == Kind.NUMPY_SUM:
        var explicit = numpy_sum(mapped).as_float()
        assert_equal(bitcast[DType.uint64](eager), bitcast[DType.uint64](explicit), "explicit sum")
    else:
        var explicit = numpy_mean(mapped).as_float()
        assert_equal(bitcast[DType.uint64](eager), bitcast[DType.uint64](explicit), "explicit mean")
    assert_equal(bitcast[DType.uint64](compiled), bitcast[DType.uint64](eager), String(phrase))
    print("bits", String(phrase), bitcast[DType.uint64](eager), bitcast[DType.uint64](compiled), sep=",")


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
    var wrong_shape = Noun(List[Float64]([1., 2.]))
    wrong_shape._dimensions.append(3)
    var wrong_storage = Noun(List[Float64]([1., 2.]))
    wrong_storage.bool_values.append(True)
    for invalid in [wrong_shape^, wrong_storage^]:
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
        raise Error("expected malformed noun rejection")
    var snan = bitcast[DType.float64](UInt64(0xfff0000000012345))
    var qnan = bitcast[DType.float64](UInt64(0x7ff8000000001234))
    var positive_inf = inf[DType.float64]()
    var special: List[Float64] = [
        -0., 0., 5e-324, -5e-324, 0.5, 1., 2., -1., -0.5,
        1e308, -1.e308, positive_inf, -positive_inf, snan, qnan,
        36., 37., 40., 700., 709., 710., 744., 745., 746., 1000.,
        -36., -37., -40., -700., -745., -1000.,
        bitcast[DType.float64](UInt64(0x7ff0000000004321)),
        bitcast[DType.float64](UInt64(0xfff8000000123456)),
    ]
    for x in special:
        check[phrase](Noun(x))
    for n in [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 15, 16, 17, 31, 32, 33, 63, 64, 65, 127, 128, 129, 255, 256, 257, 511, 512, 513, 8191, 8192, 8193, 65535, 65536, 65537]:
        var data = List[Float64](capacity=n)
        for i in range(n):
            data.append(special[(i * 5 + seed) % len(special)])
        var y = Noun.from_owned_float64(data^)
        check[phrase](y)
        check[phrase](y.with_shape([1, n, 1]))
        # Homogeneous data distinguishes zero signs, underflow tails and infinity
        # without NaNs masking discrepancies elsewhere in the array.
        for value in [0., -0., 5e-324, -5e-324, 37., 40., 700., 744., 745., 746., 1000., -1000., positive_inf, -positive_inf]:
            check[phrase](Noun.from_owned_float64(List[Float64](length=n, fill=value)))
        for value in [snan, qnan, bitcast[DType.float64](UInt64(0xfff8000000004321))]:
            var single = List[Float64](length=n, fill=0.25)
            if n:
                single[n - 1] = value
            check[phrase](Noun.from_owned_float64(single^))
    var payload: UInt64 = 0x7ff0000000004321
    for second in [payload | (UInt64(1) << 63), payload | (UInt64(1) << 51), payload + 1]:
        for n in [9, 17, 129, 257, 8193]:
            for offset in [1, 7, 8, n - 1]:
                var data = List[Float64](length=n, fill=0.25)
                data[0] = bitcast[DType.float64](payload)
                data[offset] = bitcast[DType.float64](second)
                check[phrase](Noun.from_owned_float64(data^))
    # Explicitly cover both payload orders at the timed small/large sizes.
    # Signaling/quiet versions with the same sign/payload remain a single payload.
    for n in [9, 32, 8192, 65536]:
        for first in [UInt64(0x7ff0000000012345), UInt64(0xfff8000000043210)]:
            for second in [UInt64(0x7ff8000000012345), UInt64(0xfff8000000043210)]:
                var data = List[Float64](length=n, fill=0.25)
                data[0] = bitcast[DType.float64](first)
                data[n - 1] = bitcast[DType.float64](second)
                check[phrase](Noun.from_owned_float64(data^))
    var bits = UInt64(7849324 + seed)
    for n in [2, 7, 8, 11, 16, 33, 121, 128, 129, 251, 513, 8190, 8192, 8193]:
        for variant in range(12):
            var data = List[Float64](capacity=n)
            for _ in range(n):
                bits = bits * 6364136223846793005 + 1442695040888963407
                if variant % 3 == 0:
                    data.append(bitcast[DType.float64](bits))
                elif variant % 3 == 1:
                    data.append(special[Int(bits >> 56) % len(special)])
                else:
                    data.append(Float64(Int(bits >> 54) - 499) / 512.)
            var y = Noun.from_owned_float64(data^)
            check[phrase](y.with_shape([1, 1, n, 1]))


def check_fallback[phrase: StringLiteral](y: Noun) raises:
    comptime ast = Expr[phrase].ast
    var expected = _Verb[phrase, ast.root].Implementation.monad(y)
    var observed = Expr[phrase].monad(y)
    assert_true(observed.same_shape(expected))
    assert_true(observed.dtype == expected.dtype)
    for i in range(expected.length()):
        assert_equal(bitcast[DType.uint64](observed.float_values[i]),
                     bitcast[DType.uint64](expected.float_values[i]))


def selected[phrase: StringLiteral]() -> Bool:
    comptime ast = Expr[phrase].ast
    comptime matched = _supports_mapped_numpy_sum(ast, ast.root)
    return matched


def main() raises:
    var expect_selected = len(argv()) > 1
    assert_equal(selected["numpy_sum of scipy_special_log_expit"](), expect_selected)
    assert_equal(selected["numpy_mean of scipy_special_log_expit"](), expect_selected)
    assert_equal(selected["numpy_sum @: scipy_special_log_expit"](), expect_selected)
    assert_true(not selected["numpy_sum atop scipy_special_log_expit"]())
    assert_true(not selected["numpy_sum axis 0 of scipy_special_log_expit"]())
    assert_true(not selected["numpy_mean axis 0 of scipy_special_log_expit"]())
    assert_equal(
        Expr["(numpy_sum of scipy_special_log_expit) 0.5 1.0"].value().as_float(),
        scipy_special_log_expit(Noun(0.5)).float_value + scipy_special_log_expit(Noun(1.)).float_value,
    )
    # Reader selection and fallback are separately checked from phrase equality.
    var conflict = Noun(List[Float64]([
        bitcast[DType.float64](UInt64(0x7ff8000000123456)),
        1., 2., 3., 4., 5., 6., 7.,
        bitcast[DType.float64](UInt64(0x7ff8000000043210)),
    ]))
    assert_true(not _mapped_numpy_sum_kernel[False, LogExpit](conflict))
    assert_true(not _mapped_numpy_sum_kernel[True, LogExpit](conflict))
    var finite = Noun(List[Float64]([-1000., -0., 0., 37., 700., 1000.]))
    assert_true(Bool(_mapped_numpy_sum_kernel[False, LogExpit](finite)))
    assert_true(Bool(_mapped_numpy_sum_kernel[True, LogExpit](finite)))
    assert_true(not _mapped_numpy_sum_kernel[False, LogExpit](Noun(1.)))
    assert_true(not _mapped_numpy_sum_kernel[True, LogExpit](Noun(1.)))
    check["numpy_sum @: scipy_special_log_expit"](finite)
    check["numpy_mean @: scipy_special_log_expit"](finite)
    var matrix = finite.with_shape([2, 3])
    check_fallback["numpy_sum axis 0 of scipy_special_log_expit"](matrix)
    check_fallback["numpy_mean axis 0 of scipy_special_log_expit"](matrix)
    check_fallback["numpy_sum atop scipy_special_log_expit"](matrix)
    check_fallback["numpy_mean atop scipy_special_log_expit"](matrix)
    for seed in [117, 261, 501]:
        replay["numpy_sum of scipy_special_log_expit"](seed)
        replay["numpy_mean of scipy_special_log_expit"](seed)
    print("log_expit map-reduce replay passed")
