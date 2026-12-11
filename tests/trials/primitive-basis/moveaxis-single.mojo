"""Replay the authored moveaxis body against typed and coordinate oracles.

Run: pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/moveaxis-single.mojo
See moveaxis-single.md for the bounded domain and shared-environment commands.
"""
from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, numpy_moveaxis
from mojj._syntax import Part, parse
from mojj.nouns import shape_size


# Exact CLI alias expansions, not host-supplied permutations or fixed-rank verbs.
comptime AXES = "iota of shape of shape of right"
comptime NORMALIZED = "left gather (iota of shape of shape of right)"
comptime ORDER = "left (((tail of left) take right) append ((head of left) append ((tail of left) drop right))) (((head of left) take right) append ((increment of head of left) drop right))"
comptime MOVE = "((left gather (iota of shape of shape of right)) (left (((tail of left) take right) append ((head of left) append ((tail of left) drop right))) (((head of left) take right) append ((increment of head of left) drop right))) (iota of shape of shape of right)) transpose right"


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
    if expected.is_scalar():
        if expected.is_int():
            assert_equal(actual.as_int(), expected.as_int())
        elif expected.is_bool():
            assert_equal(actual.bool_value, expected.bool_value)
        else:
            assert_equal(bitcast[DType.uint64](actual.as_float()), bitcast[DType.uint64](expected.as_float()))
    elif expected.is_float64():
        for i in range(expected.length()):
            assert_equal(bitcast[DType.uint64](actual.float_values[i]), bitcast[DType.uint64](expected.float_values[i]))


def _pair(source_axis: Int, destination_axis: Int) -> Noun:
    return Noun(List[Int]([source_axis, destination_axis]))


def _candidate(source: Noun, source_axis: Int, destination_axis: Int) raises -> Noun:
    # This same body receives only the signed pair and the data noun.
    return Expr[MOVE].dyad(_pair(source_axis, destination_axis), source)


def _axis_order(rank: Int, source_axis: Int, destination_axis: Int) -> List[Int]:
    # Independent interval formula: no take/drop/append or transpose operation.
    var s = source_axis if source_axis >= 0 else rank + source_axis
    var d = destination_axis if destination_axis >= 0 else rank + destination_axis
    var order = List[Int]()
    for position in range(rank):
        var axis = position
        if position == d:
            axis = s
        elif s < d and s <= position and position < d:
            axis += 1
        elif d < s and d < position and position <= s:
            axis -= 1
        order.append(axis)
    return order^


def _coordinate_oracle(source: Noun, order: List[Int]) raises -> Noun:
    # Decode each output flat index and independently re-encode source coords.
    # The production typed oracle also calls _transpose; this one never does.
    var dims = source.dims()
    var output_dims = List[Int]()
    for axis in order:
        output_dims.append(dims[axis])
    var coords = List[Int](length=source.rank, fill=0)
    var ints = List[Int]()
    var floats = List[Float64]()
    var bools = List[Bool]()
    for flat in range(source.length()):
        var remaining = flat
        for position in range(source.rank - 1, -1, -1):
            var axis = order[position]
            coords[axis] = remaining % dims[axis]
            remaining //= dims[axis]
        var source_flat = 0
        for axis in range(source.rank):
            source_flat = source_flat * dims[axis] + coords[axis]
        if source.is_int():
            ints.append(source.int_values[source_flat])
        elif source.is_float64():
            floats.append(source.float_values[source_flat])
        else:
            bools.append(source.bool_values[source_flat])
    if source.is_int():
        return Noun(ints).with_shape(output_dims)
    if source.is_float64():
        return Noun(floats).with_shape(output_dims)
    return Noun(bools).with_shape(output_dims)


def _check_controls(source: Noun, s: Int, d: Int, expected_order: List[Int]) raises:
    var control = _pair(s, d)
    var axes = Expr[AXES].dyad(control, source)
    var normalized = Expr[NORMALIZED].dyad(control, source)
    var order = Expr[ORDER].dyad(normalized, axes)
    assert_true(axes.is_int())
    assert_true(normalized.is_int())
    assert_true(order.is_int())
    assert_equal(axes.dims(), List[Int]([source.rank]))
    assert_equal(normalized.dims(), List[Int]([2]))
    assert_equal(order.dims(), List[Int]([source.rank]))
    assert_equal(normalized.int_values[0], s if s >= 0 else source.rank + s)
    assert_equal(normalized.int_values[1], d if d >= 0 else source.rank + d)
    assert_equal(order.int_values, expected_order)
    for axis in range(source.rank):
        assert_equal(axes.int_values[axis], axis)


def _reject(source: Noun, s: Int, d: Int) raises:
    # Compare outcomes, including when there are no data atoms. Error text differs.
    with assert_raises(contains="gather index out of range"):
        _ = _candidate(source, s, d)
    with assert_raises(contains="numpy axis out of range"):
        _ = numpy_moveaxis(source, s, d)


def _check(source: Noun) raises -> Int:
    var original = source.copy()
    var checks = 0
    for s in range(-source.rank, source.rank):
        for d in range(-source.rank, source.rank):
            var order = _axis_order(source.rank, s, d)
            _check_controls(source, s, d, order)
            var actual = _candidate(source, s, d)
            var typed = numpy_moveaxis(source, s, d)
            var independent = _coordinate_oracle(source, order)
            _assert_same(actual, typed)
            _assert_same(actual, independent)
            # Reversing the move must restore every other axis and the raw bits.
            _assert_same(_candidate(actual, d, s), source)
            checks += 1
    _assert_same(source, original)
    for bad in [source.rank, -source.rank - 1, Int.MIN, Int.MAX]:
        _reject(source, bad, 0)
        _reject(source, 0, bad)
    return checks


def _scalar(source: Noun) raises:
    # No explicit axis is valid for a scalar. Both positions get invalid controls.
    for s in [0, -1, 1, Int.MIN, Int.MAX]:
        for d in [0, -1, 1, Int.MIN, Int.MAX]:
            _reject(source, s, d)


def _shape_admission() raises:
    var empty = Noun(List[Float64]()).with_shape([0, 1 << 60])
    _assert_same(_candidate(empty, 0, 1), Noun(List[Float64]()).with_shape([1 << 60, 0]))
    _check_controls(empty, 0, 1, List[Int]([1, 0]))
    with assert_raises(contains="shape byte count overflows Int"):
        _ = numpy_moveaxis(empty, 0, 1)

    var singleton = Noun(List[Int]([42])).with_shape(List[Int](length=65, fill=1))
    _assert_same(_candidate(singleton, 0, 64), singleton)
    _check_controls(singleton, 0, 64, _axis_order(65, 0, 64))
    with assert_raises(contains="supports at most 64 dimensions"):
        _ = numpy_moveaxis(singleton, 0, 64)
    print("Confirmed two shape-admission differences outside the grid")


def main() raises:
    var syntax = parse(String(MOVE))
    assert_equal(syntax.error, "")
    assert_true(syntax.part == Part.VERB)
    assert_equal(len(syntax.nodes), 59)
    print("Parsed one dyadic body; syntax nodes:", len(syntax.nodes))
    _shape_admission()
    var shapes = 0
    var checks = 0
    var empty_checks = 0
    var atoms = 0
    var int_special = List[Int]([Int.MIN, Int.MAX, 9007199254740993, -9007199254740993])
    # Both zeros, infinities, signed quiet NaN payloads, an sNaN and a subnormal.
    var float_bits = List[UInt64]([
        UInt64(0x8000000000000000), UInt64(0x0000000000000000),
        UInt64(0x7ff0000000000000), UInt64(0xfff0000000000000),
        UInt64(0x7ff8000000005678), UInt64(0xfff8000000001234),
        UInt64(0x7ff0000000001234), UInt64(0x0000000000000001),
    ])
    # Every shape of ranks 1..4 with extents 0..3. Enumeration builds fixtures
    # only: the candidate receives neither a rank-specialized verb nor an order.
    var shape_count = 1
    for rank in range(1, 5):
        shape_count *= 4
        for code in range(shape_count):
            var dims = List[Int](length=rank, fill=0)
            var remaining = code
            for position in range(rank - 1, -1, -1):
                dims[position] = remaining % 4
                remaining //= 4
            var count = shape_size(dims)
            var ints = List[Int]()
            var floats = List[Float64]()
            var bools = List[Bool]()
            for i in range(count):
                ints.append(int_special[i] if i < len(int_special) else i - 17)
                floats.append(bitcast[DType.float64](float_bits[i]) if i < len(float_bits) else Float64(i) + 0.5)
                bools.append((i % 5 == 0) or (i % 7 == 2))
            checks += _check(Noun(ints).with_shape(dims))
            checks += _check(Noun(floats).with_shape(dims))
            checks += _check(Noun(bools).with_shape(dims))
            if count == 0:
                empty_checks += 3 * 4 * rank * rank
            shapes += 1
            atoms += 3 * count

    _scalar(Noun(Int.MIN))
    _scalar(Noun(-0.0))
    _scalar(Noun(True))
    assert_equal(shapes, 340)
    assert_equal(checks, 56880)
    assert_equal(empty_checks, 37944)
    assert_equal(atoms, 4662)
    print("Verified:", shapes, "shapes x 3 dtypes;", checks, "signed-pair cases against two oracles;", empty_checks, "empty cases")
    print("Also:", checks, "inverse moves;", shapes * 3 * 8 + 75, "paired invalid-control rejections")
    print("Input atoms:", atoms, "; exact dtype/shape/storage and Float64 bits; source inputs unchanged")
