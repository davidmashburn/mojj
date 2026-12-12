"""Compare the compiled authored phrase with diagonal and a row/column oracle.

Run: pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/diagonal-gather.mojo
"""
from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun
from mojj.diagonal import diagonal


# Exact CLI expansion; diagonal-gather.py checks parity before compilation.
comptime DIAGONAL = "((iota of (minimum insert) of shape) plus (iota of (minimum insert) of shape) times (tail of shape)) gather ravel"
# Tempting shorter arithmetic, but eagerly forming width + 1 can overflow.
comptime EAGER_STRIDE = "((iota of (minimum insert) of shape) times (1 plus tail of shape)) gather ravel"


def _assert_same(actual: Noun, expected: Noun) raises:
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.length(), expected.length())
    if expected.is_int():
        assert_equal(actual.int_values, expected.int_values)
    elif expected.is_bool():
        assert_equal(actual.bool_values, expected.bool_values)
    else:
        for i in range(expected.length()):
            assert_equal(
                bitcast[DType.uint64](actual.float_values[i]),
                bitcast[DType.uint64](expected.float_values[i]),
            )


def _check(source: Noun, expected: Noun) raises:
    # No host-computed indices enter the candidate.
    var actual = Expr[DIAGONAL].monad(source)
    _assert_same(actual, diagonal(source))
    _assert_same(actual, expected)


def _shape(rows: Int, columns: Int) raises:
    var int_patterns = List[Int]([
        Int.MIN, Int.MAX, 9007199254740993, -9007199254740993, 0, -1, 17, -23,
    ])
    var float_bits = List[UInt64]([
        UInt64(0x8000000000000000), UInt64(0x0000000000000000),
        UInt64(0x7ff0000000000000), UInt64(0xfff0000000000000),
        UInt64(0x7ff8000000001234), UInt64(0xfff8000000005678),
        UInt64(0x7ff0000000004321), UInt64(0x3ff0000000000001),
    ])
    var ints = List[Int]()
    var floats = List[Float64]()
    var bools = List[Bool]()
    var expected_ints = List[Int]()
    var expected_floats = List[Float64]()
    var expected_bools = List[Bool]()
    # Independent selection: visit rows/columns and retain equal coordinates.
    # On the 8x8 fixture every Int/Float64 pattern occurs on the diagonal.
    for row in range(rows):
        for column in range(columns):
            var pattern = (row + 2 * column) % len(int_patterns)
            var integer = int_patterns[pattern]
            var floating = bitcast[DType.float64](float_bits[pattern])
            var boolean = (row * 3 + column) % 5 == 0
            ints.append(integer)
            floats.append(floating)
            bools.append(boolean)
            if row == column:
                expected_ints.append(integer)
                expected_floats.append(floating)
                expected_bools.append(boolean)
    var dims = List[Int]([rows, columns])
    _check(Noun(ints).with_shape(dims), Noun(expected_ints))
    _check(Noun(floats).with_shape(dims), Noun(expected_floats))
    _check(Noun(bools).with_shape(dims), Noun(expected_bools))


def _empty_extremes() raises:
    # Shape metadata only: neither axis order allocates Int.MAX atoms.
    for dims in [List[Int]([0, Int.MAX]), List[Int]([Int.MAX, 0])]:
        _check(Noun(List[Int]()).with_shape(dims), Noun(List[Int]()))
        _check(Noun(List[Float64]()).with_shape(dims), Noun(List[Float64]()))
        _check(Noun(List[Bool]()).with_shape(dims), Noun(List[Bool]()))
    var source = Noun(List[Int]()).with_shape([0, Int.MAX])
    with assert_raises(contains="Int overflow in addition"):
        _ = Expr[EAGER_STRIDE].monad(source)


def _invalid_ranks() raises:
    # All six are rejected by the shipped rank-two word. Four are accepted by
    # this unguarded phrase, so its bound is explicitly a rank-two fragment.
    for source in [
        Noun(List[Int]()),
        Noun(List[Int]([7])),
        Noun(List[Int]([0, 1, 2, 3, 4, 5, 6, 7])).with_shape([2, 2, 2]),
        Noun(List[Int]()).with_shape([2, 0, 3]),
    ]:
        with assert_raises(contains="rank-two"):
            _ = diagonal(source)
        _ = Expr[DIAGONAL].monad(source)
    for source in [Noun(7), Noun(List[Int]([10, 20, 30]))]:
        with assert_raises(contains="rank-two"):
            _ = diagonal(source)
        with assert_raises():
            _ = Expr[DIAGONAL].monad(source)


def main() raises:
    var nouns = 0
    for rows in range(6):
        for columns in range(6):
            _shape(rows, columns)
            nouns += 3
    _shape(8, 8)
    nouns += 3
    _empty_extremes()
    nouns += 6
    _invalid_ranks()
    assert_equal(nouns, 117)
    print(nouns, "rank-two nouns: phrase matches typed diagonal and row/column expectation")
    print("6 invalid-rank probes: 4 acceptance mismatches; 2 shared rejections")
    print("width + 1 alternative overflows on 0 x Int.MAX; selected phrase succeeds")
