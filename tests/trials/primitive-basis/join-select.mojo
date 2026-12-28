"""Check two-input joins and matched-frame selection via array cells."""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_raises

import mojj as jj
from test_reference_expr import same


def _compare[phrase: StringLiteral](x: jj.Noun, y: jj.Noun, expected: jj.Noun) raises:
    same(jj.Expr[phrase].dyad(x, y), expected)
    same(jj.Expr[phrase, optimize=False].dyad(x, y), expected)


def _pair(x: jj.Noun, y: jj.Noun) raises:
    var items: List[jj.Noun] = [x.copy(), y.copy()]
    _compare["append"](x, y, jj.numpy_concatenate(items))
    _compare["append rank _1"](x, y, jj.numpy_concatenate(items, 1))
    _compare["append rank _2"](x, y, jj.numpy_concatenate(items, 2))
    _compare["(ravel of left) append (ravel of right)"](
        x, y, jj.numpy_concatenate(items, None)
    )
    _compare["laminate"](x, y, jj.numpy_stack(items))
    _compare["laminate rank _1"](x, y, jj.numpy_stack(items, 1))
    _compare["laminate rank _2"](x, y, jj.numpy_stack(items, 2))
    _compare["laminate rank 0"](x, y, jj.numpy_stack(items, -1))


def _select[optimize: Bool](mask: jj.Noun, x: jj.Noun, y: jj.Noun) raises:
    # False selects position 0, true selects position 1.
    var pairs = jj.Expr["append rank 0", optimize=optimize].dyad(y, x)
    var chosen = jj.Expr["gather rank 0 1", optimize=optimize].dyad(mask, pairs)
    same(chosen, jj.numpy_where(mask, x, y))


def _where(mask: jj.Noun, x: jj.Noun, y: jj.Noun) raises:
    _select[True](mask, x, y)
    _select[False](mask, x, y)


def main() raises:
    var bits = jj.Noun(List[Bool]([True, False, False, True])).with_shape([1, 2, 2])
    var ints = jj.Noun(List[Int]([Int.MAX, Int.MIN, 9007199254740993, 0])).with_shape([1, 2, 2])
    var snan = bitcast[DType.float64](UInt64(0x7FF0000000000012))
    var qnan = bitcast[DType.float64](UInt64(0xFFF8000000000013))
    var reals = jj.Noun(List[Float64]([-0.0, 0.0, snan, qnan])).with_shape([1, 2, 2])
    var alternatives = jj.Noun(List[Float64]([1.0, snan, -0.0, 2.0])).with_shape([1, 2, 2])
    var cases: List[jj.Noun] = [bits.copy(), ints.copy(), reals.copy()]
    for i in range(len(cases)):
        for j in range(len(cases)):
            _pair(cases[i], cases[j])
        _where(bits, cases[i], cases[i].at(1))
        _where(jj.Noun(True), cases[i].at(0), cases[i])
    _where(bits, reals, alternatives)
    _where(jj.Noun(False), jj.Noun(1.0), jj.Noun(-0.0))

    # Different lengths along the chosen axis are legal for concatenate.
    var shorter = jj.Noun(List[Int]([3, 4])).with_shape([1, 1, 2])
    var mixed: List[jj.Noun] = [shorter.copy(), bits.copy()]
    _compare["append rank _1"](shorter, bits, jj.numpy_concatenate(mixed, -2))
    with assert_raises(contains="matching shapes"):
        _ = jj.numpy_stack(mixed, 1)

    for shape in List[List[Int]]([List[Int]([0, 2, 3]), List[Int]([2, 0, 3]), List[Int]([2, 3, 0])]):
        var mask = jj.Noun(List[Bool]()).with_shape(shape)
        var empty = jj.Noun(List[Int]()).with_shape(shape)
        _pair(mask, empty)
        _where(mask, empty, jj.Noun(Int.MIN))
