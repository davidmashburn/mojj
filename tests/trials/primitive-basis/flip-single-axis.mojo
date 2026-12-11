"""Replay one parsed dyadic flip body against the independent typed oracle.

Run: pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/flip-single-axis.mojo
"""
from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, numpy_flip
from mojj._syntax import Part, parse
from mojj.nouns import shape_size


# Exact expansion of the five named verbs in flip-single-axis.mojj.
comptime FLIP = "(reverse of ((left gather (iota of shape of shape of right)) rotate (reverse of (iota of shape of shape of right)))) transpose (reverse of (((left gather (iota of shape of shape of right)) rotate (iota of shape of shape of right)) transpose right))"


def _assert_same(actual: Noun, expected: Noun) raises:
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.rank, expected.rank)
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.length(), expected.length())
    # Assert the storage type even for empty nouns, not just their display.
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
            assert_equal(
                bitcast[DType.uint64](actual.float_values[i]),
                bitcast[DType.uint64](expected.float_values[i]),
            )


def _candidate(source: Noun, axis: Int) raises -> Noun:
    # One verb for every shape, dtype and axis; no host-computed map or verb.
    return Expr[FLIP].dyad(Noun(axis), source)


def _check_controls(source: Noun, axis: Int) raises:
    var control = Noun(axis)
    var axes = Expr["iota of shape of shape of right"].dyad(control, source)
    var selected = Expr["left gather (iota of shape of shape of right)"].dyad(control, source)
    var forward = Expr["(left gather (iota of shape of shape of right)) rotate (iota of shape of shape of right)"].dyad(control, source)
    var backward = Expr["reverse of ((left gather (iota of shape of shape of right)) rotate (reverse of (iota of shape of shape of right)))"].dyad(control, source)
    assert_true(axes.is_int())
    assert_true(selected.is_int())
    assert_true(selected.is_scalar())
    assert_true(forward.is_int())
    assert_true(backward.is_int())
    # Host arithmetic checks the emitted controls; it supplies none of them.
    var normalized = axis if axis >= 0 else axis + source.rank
    assert_equal(selected.as_int(), normalized)
    for i in range(source.rank):
        assert_equal(axes.int_values[i], i)
        assert_equal(forward.int_values[i], (i + normalized) % source.rank)
        assert_equal(backward.int_values[i], (i + source.rank - normalized) % source.rank)


def _reject(source: Noun, axis: Int) raises:
    # Different diagnostics, same success/error outcome. Test the actual body,
    # including empty data, rather than a host precondition or separate guard.
    with assert_raises(contains="gather index out of range"):
        _ = _candidate(source, axis)
    with assert_raises(contains="numpy axis out of range"):
        _ = numpy_flip(source, axis)


def _check(source: Noun) raises -> Int:
    var original = source.copy()
    var checks = 0
    for axis in range(-source.rank, source.rank):
        _check_controls(source, axis)
        var actual = _candidate(source, axis)
        # Independent typed implementation, never passed into the candidate.
        _assert_same(actual, numpy_flip(source, axis))
        _assert_same(_candidate(actual, axis), source)  # Involution as well.
        checks += 1
    _assert_same(source, original)
    for bad in [source.rank, -source.rank - 1, Int.MIN, Int.MAX]:
        _reject(source, bad)
    return checks


def _scalar(source: Noun) raises:
    _assert_same(numpy_flip(source), source)
    for axis in [0, -1, 1, Int.MIN, Int.MAX]:
        _reject(source, axis)


def _shape_admission() raises:
    var empty = Noun(List[Float64]()).with_shape([0, 1 << 60])
    _assert_same(_candidate(empty, 0), empty)
    with assert_raises(contains="shape byte count overflows Int"):
        _ = numpy_flip(empty, 0)

    var singleton = Noun(List[Int]([42])).with_shape(List[Int](length=65, fill=1))
    _assert_same(_candidate(singleton, 0), singleton)
    with assert_raises(contains="supports at most 64 dimensions"):
        _ = numpy_flip(singleton, 0)
    print("Confirmed two shape-admission differences at axis zero")


def _probes() raises:
    var syntax = parse(String(FLIP))
    assert_equal(syntax.error, "")
    assert_true(syntax.part == Part.VERB)
    print("Parsed one dyadic body; syntax nodes:", len(syntax.nodes))
    # A runtime-dependent rank operand is rejected, but is unnecessary here:
    # this candidate reorders an ordinary noun axis list instead.
    var dynamic_rank = parse("reverse rank (tally of shape)")
    var bound_rank = parse("reverse rank cellRank", session=True)
    assert_true(dynamic_rank.error != "")
    assert_true(bound_rank.error != "")
    print("Dynamic rank probe:", dynamic_rank.error)
    print("Bound rank probe:", bound_rank.error)

    # A concrete reason not to substitute Float64 floor/divide for integer
    # index arithmetic. This is a scalar probe; no huge allocation is needed.
    var exact = Expr["9007199254740993"].value()
    var divided = Expr["9007199254740993 divide 1"].value()
    var quotient = Expr["floor (9007199254740993 divide 1)"].value()
    assert_true(exact.is_int())
    assert_equal(exact.as_int(), 9007199254740993)
    assert_true(divided.is_float64())
    assert_equal(divided.as_float(), Float64(9007199254740992))
    # Floor returns Int64 here, but that cannot recover the lost bit.
    assert_true(quotient.is_int())
    assert_equal(quotient.as_int(), 9007199254740992)
    print("Integer probe:", exact.as_int(), "; floor after Float64 divide:", quotient.as_int())

    var source = Noun(List[Int]([0, 1, 2, 3, 4, 5])).with_shape([2, 3])
    # These lie outside the Int64-scalar-axis contract. Record rather than
    # silently treating tolerant numeric control conversion as typed axes.
    _assert_same(Expr[FLIP].dyad(Noun(1.0), source), numpy_flip(source, 1))
    _assert_same(Expr[FLIP].dyad(Noun(True), source), numpy_flip(source, 1))
    with assert_raises(contains="requires an integer within Int64 range"):
        _ = Expr[FLIP].dyad(Noun(0.5), source)
    with assert_raises(contains="gather index out of range"):
        _ = Expr[FLIP].dyad(Noun(9007199254740993), source)
    print("Outside contract: Float64 1.0 and Bool true accepted; 0.5 and huge Int64 axis rejected")


def main() raises:
    _probes()
    _shape_admission()
    var checks = 0
    var empty_checks = 0
    var shapes = 0
    var atoms = 0
    var int_special = List[Int]([Int.MIN, Int.MAX, 9007199254740993, -9007199254740993])
    # Distinct raw bits: both zeros, infinities, signed NaN payloads, an sNaN,
    # least subnormal, and ordinary finite values. Float data never forms indices.
    var special = List[UInt64]([
        UInt64(0x8000000000000000), UInt64(0x0000000000000000),
        UInt64(0x7ff0000000000000), UInt64(0xfff0000000000000),
        UInt64(0x7ff8000000005678), UInt64(0xfff8000000001234),
        UInt64(0x7ff0000000001234), UInt64(0x0000000000000001),
    ])
    # Every shape of rank 1..4 with each extent in 0..4. Base-5 enumeration
    # builds source fixtures only; the candidate receives just source + axis.
    var shape_count = 1
    for rank in range(1, 5):
        shape_count *= 5
        for code in range(shape_count):
            var dims = List[Int](length=rank, fill=0)
            var remaining = code
            for position in range(rank - 1, -1, -1):
                dims[position] = remaining % 5
                remaining //= 5
            var count = shape_size(dims)
            var ints = List[Int]()
            var floats = List[Float64]()
            var bools = List[Bool]()
            for i in range(count):
                ints.append(int_special[i] if i < len(int_special) else i - 17)
                floats.append(bitcast[DType.float64](special[i]) if i < len(special) else Float64(i) + 0.5)
                bools.append((i % 5 == 0) or (i % 7 == 2))
            checks += _check(Noun(ints).with_shape(dims))
            checks += _check(Noun(floats).with_shape(dims))
            checks += _check(Noun(bools).with_shape(dims))
            if count == 0:
                empty_checks += 6 * rank
            shapes += 1
            atoms += 3 * count

    # A scalar has no valid explicit axis, unlike the monadic all-axis native
    # call, which returns the same scalar. Test all three scalar storage types.
    _scalar(Noun(Int.MIN))
    _scalar(Noun(-0.0))
    _scalar(Noun(True))

    assert_equal(shapes, 780)
    assert_equal(checks, 17580)
    assert_equal(empty_checks, 10068)
    assert_equal(atoms, 33330)
    print("Verified:", shapes, "shapes x 3 dtypes;", checks, "signed-axis oracle comparisons;", empty_checks, "empty comparisons")
    print("Also:", checks, "involutions;", shapes * 3 * 4 + 15, "paired invalid-axis rejections; 3 monadic scalar identities")
    print("Input atoms:", atoms, "; exact dtype/shape/storage and Float64 bits; source inputs unchanged")
