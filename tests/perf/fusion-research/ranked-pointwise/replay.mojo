"""Compare the public evaluator with each materialized word in its expression."""
from std.math import inf
from std.memory import bitcast
from std.sys import argv
from std.testing import assert_equal, assert_true
from mojj import Expr, Noun, numpy_absolute, numpy_diff, numpy_sin, numpy_sum
from mojj.strings import _Verb


comptime affine = "(numpy.subtract bind 1.0) of (10.0 bind numpy.multiply)"
comptime roots = "numpy.absolute of (numpy.sqrt of numpy.absolute)"
comptime trig = "numpy.cos of (numpy.absolute of numpy.sin)"
comptime odds = "scipy.special.expit of (numpy.add bind 0.25)"


def eager[phrase: StringLiteral, stage: Int = 0](y: Noun) raises -> Noun:
    # Invoke the implementation of each leaf separately, including its
    # ordinary validation, shape reconstruction and whole-result allocation.
    comptime R = _Verb[phrase, Expr[phrase].ast.root].Region
    comptime Word = _Verb[phrase, R.stages[stage]].Implementation
    comptime if stage + 1 == len(R.stages):
        return Word.monad(y)
    else:
        return eager[phrase, stage + 1](Word.monad(y))


def same(got: Noun, expected: Noun) raises:
    assert_true(got.dtype == expected.dtype)
    assert_equal(got.rank, expected.rank)
    assert_equal(got.dims(), expected.dims())
    assert_equal(got.length(), expected.length())
    for i in range(got.length()):
        assert_equal(bitcast[DType.uint64](got.at(i).as_float()),
                     bitcast[DType.uint64](expected.at(i).as_float()))


def compare[phrase: StringLiteral](y: Noun) raises:
    var got = Noun(0)
    var expected = Noun(0)
    var eager_error = String()
    var public_error = String()
    try:
        expected = eager[phrase](y)
    except err:
        eager_error = String(err)
    try:
        got = Expr[phrase].monad(y)
    except err:
        public_error = String(err)
    assert_equal(public_error, eager_error)
    if not eager_error:
        try:
            same(got, expected)
        except err:
            print(phrase, y.rank, y.dims())
            raise err


def unary[word: StringLiteral](y: Noun) raises:
    compare[word + " of (numpy.multiply bind 1.0)"](y)
    compare["(numpy.add bind 0.25) of " + word](y)


def words(y: Noun) raises:
    unary["numpy.exp"](y)
    unary["numpy.log"](y)
    unary["numpy.expm1"](y)
    unary["numpy.log1p"](y)
    unary["numpy.sqrt"](y)
    unary["numpy.absolute"](y)
    unary["numpy.sin"](y)
    unary["numpy.cos"](y)
    unary["numpy.tanh"](y)
    unary["scipy.special.expit"](y)
    unary["scipy.special.erf"](y)
    unary["scipy.special.erfc"](y)
    unary["scipy.special.log_expit"](y)
    unary["scipy.special.ndtr"](y)


def cases(y: Noun) raises:
    compare["numpy.absolute of (numpy.multiply bind _1.0)"](y)
    compare["numpy.absolute of (numpy.divide bind 1.0)"](y)
    compare["numpy.absolute of (numpy.subtract bind 0.0)"](y)
    compare["numpy.absolute of (numpy.add bind _0.0)"](y)
    compare["numpy.absolute of (plus bind _0.0)"](y)
    compare[affine](y)
    compare[roots](y)
    compare[trig](y)
    compare[odds](y)
    compare["(numpy.divide bind 0.0) of (numpy.subtract bind 7.0)"](y)
    compare["(0.0 bind numpy.divide) of (1.0 bind numpy.subtract)"](y)
    compare["(1 bind plus) of (plus bind _9007199254740993)"](y)
    compare["(plus bind _0.5) of numpy.sqrt"](y)


def main() raises:
    var nan = bitcast[DType.float64](UInt64(0x7ff800000000019a))
    var snan = bitcast[DType.float64](UInt64(0xfff000000000029b))
    var max_finite = bitcast[DType.float64](UInt64(0x7fefffffffffffff))
    var pool = List[Float64]([
        -0., 0., -1., 1., 5.e-324, -5.e-324, 1.e-307, -1.e-307,
        Float64("0.1" if len(argv()) else "0.2"), -38., 710., -710.,
        max_finite, -max_finite, inf[DType.float64](), -inf[DType.float64](),
        nan, -nan, snan, -snan,
    ])
    for atom in pool:
        cases(Noun(atom))
        words(Noun(atom))
    comptime R = _Verb[affine, Expr[affine].ast.root].Region
    for rank in range(1, 66):
        var dims = List[Int](length=rank, fill=1)
        dims[0] = 7 if rank > 1 else 63
        dims[rank - 1] = 9 if rank > 1 else 63
        var values = List[Float64](capacity=63)
        for i in range(63):
            values.append(pool[(i * 7 + rank) % len(pool)])
        var y = Noun.from_owned_float64(values^)
        y.set_shape(dims)
        assert_true(R.accepts(y))
        assert_equal(eager[affine](y).dims(), dims)
        cases(y)
        if rank in (1, 2, 9, 64, 65):
            words(y)
        for axis in [0, rank // 2, rank - 1]:
            var empty_dims = dims.copy()
            empty_dims[axis] = 0
            var empty = Noun(List[Float64]()).with_shape(empty_dims)
            cases(empty)
    for first in [0, 1, 2]:
        var huge = List[Int](length=3, fill=Int.MAX)
        huge[first] = 0
        var y = Noun(List[Float64]()).with_shape(huge)
        cases(y)
        words(y)

    var state = UInt64(367983711)
    var random = List[Float64](capacity=4097)
    for _ in range(4097):
        state = state * 6364136223846793005 + 1442695040888963407
        random.append(bitcast[DType.float64](state))
    var all_bits = Noun.from_owned_float64(random^)
    all_bits.set_shape([17, 241])
    words(all_bits)
    cases(all_bits)
    compare["numpy.cos of numpy.absolute"](all_bits)
    compare["numpy.absolute of numpy.sqrt"](all_bits)
    compare["numpy.log1p of (numpy.absolute of numpy.expm1)"](all_bits)

    var y = Noun(List[Float64]([1., -2., 3., -4., 5., -6.])).with_shape([2, 3])
    assert_true(R.accepts(y))
    for invalid in range(7):
        var broken = y.copy()
        if invalid == 0:
            broken._dimensions = [2, 2]
        elif invalid == 1:
            broken._dimensions = [-1, 6]
        elif invalid == 2:
            broken._dimensions = [Int.MAX, 2]
        elif invalid == 3:
            broken.bool_values.append(True)
        elif invalid == 4:
            broken.rank = 1
        elif invalid == 5:
            broken.rank = -1
        else:
            broken.rank = 3
        assert_true(not R.accepts(broken))
        compare[affine](broken)
        compare[roots](broken)
    # J scalar agreement can succeed on unused foreign storage. Eligibility
    # must leave this decision to its actual first word.
    y.bool_values.append(True)
    compare["numpy.sqrt of (1 bind plus)"](y)
    var ints = Noun(List[Int]([1, 2, 3, 4])).with_shape([2, 2])
    compare[affine](ints)
    compare[trig](ints)
    compare[roots](Noun(True))
    var scalar = Noun(7.0)
    scalar.float_values.append(7.)
    compare[roots](scalar)
    var m = Noun(List[Float64]([1., 2., 4., 8., 16., 32.])).with_shape([2, 3])
    comptime difference = "numpy.diff axis 0 of numpy.sin"
    comptime Diff = _Verb[difference, Expr[difference].ast.root].Region
    assert_true(not Diff.accepts(m))
    same(Expr[difference].monad(m), numpy_diff(numpy_sin(m), 0))
    same(Expr["numpy.diff of numpy.absolute"].monad(m), numpy_diff(numpy_absolute(m)))
    same(Expr["numpy.sum of numpy.sin"].monad(m), numpy_sum(numpy_sin(m)))
    print("ranked pointwise public/eager replay passed")
