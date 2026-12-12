"""Scalar extension of copy-gather, checked against native copy and repetition.

Run: pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/copy-scalar.mojo
"""
from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun
from mojj.arrays import Copy
from mojj._syntax import Part, parse
from mojj.nouns import shape_size


# Exact CLI alias expansions, checked by copy-scalar.py.
comptime NORMAL_COUNTS = "(tally of right) reshape left"
comptime COPY_INDICES = "((plus insert of ((plus insert prefix) (less_equal table) (iota of (plus insert)))) of ((tally of right) reshape left))"
comptime COPY_ITEMS = "((plus insert of ((plus insert prefix) (less_equal table) (iota of (plus insert)))) of ((tally of right) reshape left)) gather right"


def _assert_same(actual: Noun, expected: Noun) raises:
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.rank, expected.rank)
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.length(), expected.length())
    # All copy results are arrays, including copies of scalar sources.
    assert_equal(actual.int_values, expected.int_values)
    assert_equal(actual.bool_values, expected.bool_values)
    assert_equal(len(actual.float_values), len(expected.float_values))
    for i in range(len(expected.float_values)):
        assert_equal(bitcast[DType.uint64](actual.float_values[i]),
                     bitcast[DType.uint64](expected.float_values[i]))


def _empty_like(source: Noun) -> Noun:
    if source.is_float64():
        return Noun(List[Float64]())
    if source.is_int():
        return Noun(List[Int]())
    return Noun(List[Bool]())


def _repeat(counts: Noun, source: Noun) raises -> Noun:
    """Independent nested repetition; no expression, ends, table or gather."""
    var dims = source.dims()
    var items = 1
    if source.is_scalar():
        dims.append(0)
        if not counts.is_scalar():
            items = counts.length()
    else:
        items = dims[0]
    var width = 1
    for axis in range(1, len(dims)):
        width *= dims[axis]
    var expected = _empty_like(source)
    var total = 0
    for item in range(items):
        var count = counts.as_int() if counts.is_scalar() else counts.int_values[item]
        total += count
        for _ in range(count):
            for column in range(width):
                var atom = source.at(0 if source.is_scalar() else item * width + column)
                if source.is_float64():
                    expected.float_values.append(atom.as_float())
                elif source.is_int():
                    expected.int_values.append(atom.as_int())
                else:
                    expected.bool_values.append(atom.as_bool())
    dims[0] = total
    return expected.with_shape(dims)


def _check(counts: Noun, source: Noun) raises:
    var expected = _repeat(counts, source)
    _assert_same(Expr[COPY_ITEMS].dyad(counts, source), expected)
    _assert_same(Copy.dyad(counts, source), expected)
    var normal = Expr[NORMAL_COUNTS].dyad(counts, source)
    var indices = Expr[COPY_INDICES].dyad(counts, source)
    assert_true(normal.is_int())
    var items = 1 if source.is_scalar() else source.axis_length(0)
    # Reducing a single Boolean row performs no addition: those zero indices
    # remain Bool (also when empty). Other row counts yield Int64 indices.
    assert_true(indices.is_bool() if items == 1 else indices.is_int())
    assert_equal(normal.dims(), List[Int]([items]))
    assert_equal(indices.dims(), List[Int]([expected.axis_length(0)]))
    # Host repetition checks emitted controls, never supplies candidate inputs.
    var position = 0
    for item in range(items):
        var count = counts.as_int() if counts.is_scalar() else counts.int_values[item]
        assert_equal(normal.int_values[item], count)
        for _ in range(count):
            assert_equal(Int(indices.at(position).as_bool()) if indices.is_bool()
                         else indices.int_values[position], item)
            position += 1


def _sweep(source: Noun) raises -> Tuple[Int, Int]:
    for count in range(5):
        _check(Noun(count), source)
    var items = 1 if source.is_scalar() else source.axis_length(0)
    var patterns = 1
    for _ in range(items):
        patterns *= 3
    for encoded in range(patterns):
        var counts = List[Int]()
        var rest = encoded
        for _ in range(items):
            counts.append(rest % 3)
            rest //= 3
        _check(Noun(counts), source)
    return (5, patterns)


def _shape(dims: List[Int], seed: Int = 0) raises -> Tuple[Int, Int]:
    var integer_patterns = List[Int]([
        Int.MIN, Int.MAX, 9007199254740993, -9007199254740993, 0, -1, 17, -23,
    ])
    var float_bits = List[UInt64]([
        UInt64(0x8000000000000000), UInt64(0x0000000000000000),
        UInt64(0x7ff0000000000000), UInt64(0xfff0000000000000),
        UInt64(0x7ff8000000001234), UInt64(0xfff8000000005678),
        UInt64(0x7ff0000000004321), UInt64(0x0000000000000001),
    ])
    var ints = List[Int]()
    var floats = List[Float64]()
    var bools = List[Bool]()
    for i in range(shape_size(dims)):
        var pattern = (i + seed) % len(integer_patterns)
        ints.append(integer_patterns[pattern])
        floats.append(bitcast[DType.float64](float_bits[pattern]))
        bools.append((i + seed) % 3 == 1)
    var scalar_checks = 0
    var vector_checks = 0
    for source in [Noun(ints).with_shape(dims), Noun(floats).with_shape(dims),
                   Noun(bools).with_shape(dims)]:
        var counts = _sweep(source)
        scalar_checks += counts[0]
        vector_checks += counts[1]
    return (scalar_checks, vector_checks)


def _outside_domain() raises:
    var source = Noun(List[Int]([10, 20, 30]))
    with assert_raises(contains="lengths disagree"):
        _ = Copy.dyad(Noun(List[Int]([1, 0])), source)
    _assert_same(Expr[COPY_ITEMS].dyad(Noun(List[Int]([1, 0])), source), Noun(List[Int]([10, 30])))
    with assert_raises(contains="lengths disagree"):
        _ = Copy.dyad(Noun(List[Int]([1, 0, 0, 2])), source)
    _assert_same(Expr[COPY_ITEMS].dyad(Noun(List[Int]([1, 0, 0, 2])), source), Noun(List[Int]([10])))

    var pair = Noun(List[Int]([10, 20]))
    with assert_raises(contains="nonnegative"):
        _ = Copy.dyad(Noun(List[Int]([-1, 2])), pair)
    _assert_same(Expr[COPY_ITEMS].dyad(Noun(List[Int]([-1, 2])), pair), Noun(List[Int]([20])))
    with assert_raises(contains="integer within Int64 range"):
        _ = Copy.dyad(Noun(0.5), pair)
    _assert_same(Expr[COPY_ITEMS].dyad(Noun(0.5), pair), Noun(List[Int]([10])))
    var ranked_counts = Noun(List[Int]([1, 2])).with_shape([1, 2])
    # Public Copy rank-lifts count rows; _control's atom/list check is not
    # the public admission rule for higher-rank left arguments.
    _assert_same(Copy.dyad(ranked_counts, pair),
                 Noun(List[Int]([10, 20, 20])).with_shape([1, 3]))
    with assert_raises(contains="gather index out of range"):
        _ = Expr[COPY_ITEMS].dyad(ranked_counts, pair)

    var empty = Noun(List[Int]()).with_shape([0, 2])
    with assert_raises(contains="nonnegative"):
        _ = Copy.dyad(Noun(-1), empty)
    _assert_same(Expr[COPY_ITEMS].dyad(Noun(-1), empty), empty)
    with assert_raises(contains="nonnegative"):
        _ = Copy.dyad(Noun(-1), pair)
    with assert_raises(contains="gather index out of range"):
        _ = Expr[COPY_ITEMS].dyad(Noun(-1), pair)
    var no_counts = Noun(List[Int]())
    with assert_raises(contains="lengths disagree"):
        _ = Copy.dyad(no_counts, pair)
    with assert_raises(contains="cannot reshape empty"):
        _ = Expr[COPY_ITEMS].dyad(no_counts, pair)

    # Native scalar-source extension accepts any count-vector length.
    var scalar = Noun(7)
    var counts = Noun(List[Int]([2, 1]))
    _assert_same(Copy.dyad(counts, scalar), _repeat(counts, scalar))
    _assert_same(Expr[COPY_ITEMS].dyad(counts, scalar), Noun(List[Int]([7, 7])))
    _assert_same(Copy.dyad(no_counts, scalar), Noun(List[Int]()))
    with assert_raises(contains="cannot reshape empty"):
        _ = Expr[COPY_ITEMS].dyad(no_counts, scalar)

    # Observations of admitted controls, not a broader conversion guarantee.
    for count in [Noun(2.0), Noun(2.000000000000001), Noun(True)]:
        var expected = _repeat(Noun(1 if count.is_bool() else 2), pair)
        _assert_same(Expr[COPY_ITEMS].dyad(count, pair), expected)
        _assert_same(Copy.dyad(count, pair), expected)
    print("Outside domain: 8 mismatches; 2 shared rejections; 3 admitted Bool/Float64 controls")


def _limits() raises:
    for source in [Noun(List[Int]()), Noun(List[Float64]()), Noun(List[Bool]())]:
        # All metadata-only: these never request a giant nonempty allocation.
        var empty = source.with_shape([0, Int.MAX, Int.MAX])
        _assert_same(Copy.dyad(Noun(Int.MAX), empty), empty)
        _assert_same(Expr[COPY_ITEMS].dyad(Noun(Int.MAX), empty), empty)
        var trailing = source.with_shape([2, 0, Int.MAX])
        var expected = source.with_shape([4, 0, Int.MAX])
        _assert_same(Copy.dyad(Noun(2), trailing), expected)
        _assert_same(Expr[COPY_ITEMS].dyad(Noun(2), trailing), expected)

        var row = source.with_shape([1, 0])
        expected = source.with_shape([Int.MAX, 0])
        _assert_same(Copy.dyad(Noun(Int.MAX), row), expected)
        with assert_raises(contains="array storage byte count overflows Int"):
            _ = Expr[COPY_ITEMS].dyad(Noun(Int.MAX), row)
        # Zero copies still try to materialize one count per source item.
        _assert_same(Copy.dyad(Noun(0), expected), source.with_shape([0, 0]))
        with assert_raises(contains="array storage byte count overflows Int"):
            _ = Expr[COPY_ITEMS].dyad(Noun(0), expected)

    var pair = Noun(List[Int]()).with_shape([2, 0])
    with assert_raises(contains="copy result exceeds Int64 range"):
        _ = Copy.dyad(Noun(Int.MAX), pair)
    with assert_raises(contains="Int overflow in addition"):
        _ = Expr[COPY_ITEMS].dyad(Noun(Int.MAX), pair)
    var counts = Noun(List[Int]([Int.MAX, 1]))
    with assert_raises(contains="Int overflow in copy"):
        _ = Copy.dyad(counts, pair)
    with assert_raises(contains="Int overflow in addition"):
        _ = Expr[COPY_ITEMS].dyad(counts, pair)
    with assert_raises(contains="array storage byte count overflows Int"):
        _ = Copy.dyad(Noun(Int.MAX), Noun(7))
    with assert_raises(contains="array storage byte count overflows Int"):
        _ = Expr[COPY_ITEMS].dyad(Noun(Int.MAX), Noun(7))
    print("Limits: 6 matching extreme empties; 6 resource mismatches; 3 shared overflow rejections")


def main() raises:
    var syntax = parse(String(COPY_ITEMS))
    assert_true(syntax.error == "")
    assert_true(syntax.part == Part.VERB)
    print("Parsed one dyadic body; syntax nodes:", len(syntax.nodes))
    var shapes = List[List[Int]]()
    shapes.append(List[Int]())
    for n in range(5):
        shapes.append(List[Int]([n]))
        for width in range(5):
            shapes.append(List[Int]([n, width]))
    for a in range(3):
        for b in range(3):
            for c in range(3):
                shapes.append(List[Int]([a, b, c]))
    var scalar_checks = 0
    var vector_checks = 0
    for dims in shapes:
        var counts = _shape(dims)
        scalar_checks += counts[0]
        vector_checks += counts[1]
    # Scalar fixtures cover every special integer / Float64 pattern as well.
    for seed in range(1, 8):
        var counts = _shape(List[Int](), seed)
        scalar_checks += counts[0]
        vector_checks += counts[1]
    assert_equal(len(shapes), 58)
    assert_equal(scalar_checks, 975)
    assert_equal(vector_checks, 2601)
    print(scalar_checks, "scalar-count and", vector_checks,
          "matched-vector copies: phrase and native match independent repetition")
    _outside_domain()
    _limits()
