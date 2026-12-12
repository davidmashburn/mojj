"""Replay one counted-rotation Expr against independent coordinate expectations.

Run: pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/rot90-count.mojo
"""
from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun
from mojj._syntax import Part, parse


# Exact CLI expansions; rot90-count.py audits parity and the billed leaf set.
comptime SIGNS = "((iota 2) bind gather) of (rotate bind 1 1 _1 _1) of left"
comptime INDEX_GRID = "((rotate bind (iota 2)) of left) transpose (iota of ((((iota 2) bind gather) of (rotate bind 1 1 _1 _1) of left) times (shape of right)))"
comptime ROT90_COUNT = "(((rotate bind (iota 2)) of left) transpose (iota of ((((iota 2) bind gather) of (rotate bind 1 1 _1 _1) of left) times (shape of right)))) gather (ravel of right)"


def _candidate(count: Int, source: Noun) raises -> Noun:
    # Just the two caller inputs; no host-generated map or selected expression.
    return Expr[ROT90_COUNT].dyad(Noun(count), source)


def _assert_same(actual: Noun, expected: Noun) raises:
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.rank, expected.rank)
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.length(), expected.length())
    assert_equal(len(actual.int_values), len(expected.int_values))
    assert_equal(len(actual.float_values), len(expected.float_values))
    assert_equal(len(actual.bool_values), len(expected.bool_values))
    assert_equal(actual.int_values, expected.int_values)
    assert_equal(actual.bool_values, expected.bool_values)
    for i in range(expected.length()):
        if expected.is_float64():
            assert_equal(
                bitcast[DType.uint64](actual.float_values[i]),
                bitcast[DType.uint64](expected.float_values[i]),
            )


def _quarter(count: Int) -> Int:
    # Oracle only. Bounded remainder before any addition, safe at both extrema.
    var quarter = count % 4
    return quarter + 4 if quarter < 0 else quarter


def _oracle(count: Int, source: Noun) raises -> Noun:
    # Direct output-to-input coordinate cases, independent of signed iota,
    # rotate, transpose, gather and the candidate's short cyclic sign data.
    var quarter = _quarter(count)
    var h = source.dims()[0]
    var w = source.dims()[1]
    var out_h = w if quarter % 2 else h
    var out_w = h if quarter % 2 else w
    var ints = List[Int]()
    var floats = List[Float64]()
    var bools = List[Bool]()
    # Iterate flat atoms: an empty [Int.MAX, 0] must not loop Int.MAX rows.
    for flat in range(source.length()):
        var row = flat // out_w
        var col = flat % out_w
        var input_row = row
        var input_col = col
        if quarter == 1:
            input_row = col
            input_col = w - 1 - row
        elif quarter == 2:
            input_row = h - 1 - row
            input_col = w - 1 - col
        elif quarter == 3:
            input_row = h - 1 - col
            input_col = row
        var input_flat = input_row * w + input_col
        if source.is_int():
            ints.append(source.int_values[input_flat])
        elif source.is_float64():
            floats.append(source.float_values[input_flat])
        else:
            bools.append(source.bool_values[input_flat])
    var dims = List[Int]([out_h, out_w])
    if source.is_int():
        return Noun(ints).with_shape(dims)
    if source.is_float64():
        return Noun(floats).with_shape(dims)
    return Noun(bools).with_shape(dims)


struct Stats:
    var comparisons: Int
    var empty: Int
    var even: Int
    var inputs: Int
    var atoms: Int

    def __init__(out self):
        self.comparisons = 0
        self.empty = 0
        self.even = 0
        self.inputs = 0
        self.atoms = 0


def _check(source: Noun, counts: List[Int], mut stats: Stats) raises:
    var original = source.copy()
    stats.inputs += 1
    stats.atoms += source.length()
    for count in counts:
        var actual = _candidate(count, source)
        _assert_same(actual, _oracle(count, source))
        # Never negate the raw count: Int.MIN is among the caller inputs.
        _assert_same(_candidate(-_quarter(count), actual), source)
        _assert_same(source, original)
        stats.comparisons += 1
        stats.empty += Int(source.length() == 0)
        stats.even += Int(_quarter(count) % 2 == 0)


def _controls(counts: List[Int]) raises:
    var source = Noun(List[Int]([11, 12, 13, 14, 15, 16])).with_shape([2, 3])
    for count in counts:
        var control = Noun(count)
        var quarter = _quarter(count)
        var order = Expr["(rotate bind (iota 2)) of left"].dyad(control, source)
        var signs = Expr[SIGNS].dyad(control, source)
        var grid = Expr[INDEX_GRID].dyad(control, source)
        assert_true(order.is_int())
        assert_true(signs.is_int())
        assert_true(grid.is_int())
        assert_equal(order.dims(), List[Int]([2]))
        assert_equal(signs.dims(), List[Int]([2]))
        assert_equal(order.int_values, List[Int]([quarter % 2, 1 - quarter % 2]))
        assert_equal(signs.int_values[0], 1 if quarter < 2 else -1)
        assert_equal(signs.int_values[1], 1 if quarter == 0 or quarter == 3 else -1)
        # Check the full shaped map against coordinate expectations, not only
        # that applying it happens to preserve the repeated fixture values.
        var sites = Noun(List[Int]([0, 1, 2, 3, 4, 5])).with_shape([2, 3])
        _assert_same(grid, _oracle(count, sites))


def _shape(h: Int, w: Int, counts: List[Int], mut stats: Stats) raises:
    var int_patterns = List[Int]([
        Int.MIN, Int.MAX, 9007199254740993, -9007199254740993,
        0, -1, 17, -23,
    ])
    var float_bits = List[UInt64]([
        UInt64(0x8000000000000000), UInt64(0x0000000000000000),
        UInt64(0x7ff0000000000000), UInt64(0xfff0000000000000),
        UInt64(0x7ff8000000001234), UInt64(0xfff8000000005678),
        UInt64(0x7ff0000000004321), UInt64(0x0000000000000001),
        UInt64(0x8000000000000001), UInt64(0x3ff0000000000001),
        UInt64(0xc004000000000000), UInt64(0x0010000000000000),
    ])
    var ints = List[Int]()
    var floats = List[Float64]()
    var bools = List[Bool]()
    # Metadata-only empties may have an Int.MAX nonzero extent.
    var atoms = 0 if h == 0 or w == 0 else h * w
    for i in range(atoms):
        ints.append(int_patterns[i] if i < len(int_patterns) else i * 7 - 19)
        floats.append(bitcast[DType.float64](float_bits[i % len(float_bits)]))
        bools.append(i % 5 == 0 or i % 7 == 2)
    var dims = List[Int]([h, w])
    _check(Noun(ints).with_shape(dims), counts, stats)
    var float_source = Noun(floats).with_shape(dims)
    for i in range(atoms):
        assert_equal(bitcast[DType.uint64](float_source.float_values[i]),
                     float_bits[i % len(float_bits)])
    _check(float_source, counts, stats)
    _check(Noun(bools).with_shape(dims), counts, stats)


def _outside_domain() raises:
    var source = Noun(List[Int]([11, 12, 13, 14, 15, 16])).with_shape([2, 3])
    # No promised type/rank guard: document what the actual body admits.
    _assert_same(Expr[ROT90_COUNT].dyad(Noun(1.0), source), _oracle(1, source))
    _assert_same(Expr[ROT90_COUNT].dyad(Noun(True), source), _oracle(1, source))
    _assert_same(Expr[ROT90_COUNT].dyad(Noun(List[Int]([1])), source), _oracle(1, source))
    _assert_same(Expr[ROT90_COUNT].dyad(Noun(List[Int]()), source), source)
    with assert_raises(contains="rotate requires an integer within Int64 range"):
        _ = Expr[ROT90_COUNT].dyad(Noun(1.5), source)
    with assert_raises(contains="rotate count has too many axes"):
        _ = Expr[ROT90_COUNT].dyad(Noun(List[Int]([0, 1])), source)
    # Check actual non-rank-two behavior rather than assuming an API guard.
    with assert_raises():
        _ = _candidate(1, Noun(7))
    with assert_raises():
        _ = _candidate(1, Noun(List[Int]([1, 2, 3])))
    with assert_raises():
        _ = _candidate(1, Noun(List[Int]([1, 2, 3, 4])).with_shape([1, 2, 2]))
    print("Outside-domain controls: 4 admitted, 5 rejected (not a strict Int64/rank guard)")


def main() raises:
    var syntax = parse(String(ROT90_COUNT))
    assert_equal(syntax.error, "")
    assert_true(syntax.part == Part.VERB)
    assert_equal(len(syntax.nodes), 33)
    print("One parsed dyadic body; syntax nodes:", len(syntax.nodes))
    var counts = List[Int]()
    for k in range(-12, 13):
        counts.append(k)
    for offset in range(8):
        counts.append(Int.MIN + offset)
        counts.append(Int.MAX - offset)
    for magnitude in [1 << 53, 1 << 62]:
        for offset in range(-4, 5):
            counts.append(magnitude + offset)
            counts.append(-magnitude - offset)
    assert_equal(len(counts), 77)
    for i in range(len(counts)):
        for j in range(i):
            assert_true(counts[i] != counts[j])
    _controls(counts)
    var stats = Stats()
    for h in range(8):
        for w in range(8):
            _shape(h, w, counts, stats)
    for dims in [List[Int]([2, 17]), List[Int]([17, 2]),
                 List[Int]([3, 31]), List[Int]([31, 3])]:
        _shape(dims[0], dims[1], counts, stats)
    for extent in [1 << 53, (1 << 53) + 1, 1 << 60, Int.MAX]:
        _shape(0, extent, counts, stats)
        _shape(extent, 0, counts, stats)
    _outside_domain()
    assert_equal(stats.inputs, 228)
    assert_equal(stats.atoms, 3114)
    assert_equal(stats.comparisons, 17556)
    assert_equal(stats.empty, 5313)
    print("Verified 76 shapes x 3 dtypes x", len(counts), "signed Int64 counts:", stats.comparisons)
    print("Empty comparisons:", stats.empty, "; even turns:", stats.even,
          "; odd turns:", stats.comparisons - stats.even)
    print("Also", stats.comparisons, "inverse rotations and unchanged-input checks; 77 exact Int64 controls/maps")
    print("Input nouns:", stats.inputs, "; input atoms:", stats.atoms,
          "; exact dtype/shape/storage and Float64 bits, including NaN payloads")
