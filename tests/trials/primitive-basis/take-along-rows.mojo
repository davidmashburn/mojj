"""Replay the CLI body; caller indices go unchanged to candidate and oracles.

Run: pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/take-along-rows.mojo
"""
from std.collections import List
from std.math import inf
from std.memory import bitcast
from std.testing import assert_equal, assert_true

from mojj import Expr, Noun, numpy_take_along_axis
from mojj.nouns import NounDType


comptime TAKE_ALONG_ROWS = "gather rank 1"


def _same(actual: Noun, expected: Noun) raises:
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.rank, expected.rank)
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.length(), expected.length())
    assert_equal(len(actual.int_values), len(expected.int_values))
    assert_equal(len(actual.float_values), len(expected.float_values))
    assert_equal(len(actual.bool_values), len(expected.bool_values))
    if expected.is_int():
        assert_equal(actual.int_values, expected.int_values)
    elif expected.is_bool():
        assert_equal(actual.bool_values, expected.bool_values)
    else:
        for i in range(expected.length()):
            assert_equal(bitcast[DType.uint64](actual.float_values[i]),
                         bitcast[DType.uint64](expected.float_values[i]))


def _source(rows: Int, width: Int, dtype: NounDType) raises -> Noun:
    var ints = List[Int]()
    var floats = List[Float64]()
    var bools = List[Bool]()
    var int_edges = List[Int]([Int.MIN, Int.MAX, 9007199254740993, -9007199254740993])
    var float_edges = List[Float64]([
        -0.0, 0.0, -1.5, 2.25, inf[DType.float64](), -inf[DType.float64](),
        bitcast[DType.float64](UInt64(0x7ff8000000005678)),
        bitcast[DType.float64](UInt64(0x7ff0000000001234)),
        bitcast[DType.float64](UInt64(0xfff8000000000042)),
        bitcast[DType.float64](UInt64(1)),
        bitcast[DType.float64](UInt64(0x8000000000000001)),
    ])
    for i in range(rows * width):
        ints.append(int_edges[i] if i < len(int_edges) else 113 * i - 501)
        floats.append(float_edges[i] if i < len(float_edges) else Float64(i) + 0.25)
        bools.append(i % 5 == 0 or i % 7 == 2)
    var dims = List[Int]([rows, width])
    if dtype == NounDType.INT:
        return Noun(ints).with_shape(dims)
    if dtype == NounDType.FLOAT64:
        return Noun(floats).with_shape(dims)
    return Noun(bools).with_shape(dims)


def _coordinate(source: Noun, indices: Noun) raises -> Noun:
    # Independent rank-two coordinate expectation, never candidate controls.
    if source.rank != 2 or indices.rank != 2 or not indices.is_int():
        raise Error("coordinate expectation requires rank-two data and Int64 indices")
    var rows = source.axis_length(0)
    var index_rows = indices.axis_length(0)
    if rows == 1:
        rows = index_rows
    elif index_rows != 1 and index_rows != rows:
        raise Error("coordinate row broadcasting fails")
    var width = source.axis_length(1)
    var selected = indices.axis_length(1)
    var ints = List[Int]()
    var floats = List[Float64]()
    var bools = List[Bool]()
    for row in range(rows):
        var source_row = 0 if source.axis_length(0) == 1 else row
        var index_row = 0 if index_rows == 1 else row
        for column in range(selected):
            var index = indices.int_values[index_row * selected + column]
            if index < -width or index >= width:
                raise Error("coordinate column out of range")
            if index < 0:
                index += width
            var position = source_row * width + index
            if source.is_int():
                ints.append(source.int_values[position])
            elif source.is_float64():
                floats.append(source.float_values[position])
            else:
                bools.append(source.bool_values[position])
    var dims = List[Int]([rows, selected])
    if source.is_int():
        return Noun(ints).with_shape(dims)
    if source.is_float64():
        return Noun(floats).with_shape(dims)
    return Noun(bools).with_shape(dims)


def _check(source: Noun, indices: Noun) raises:
    var before_source = source.copy()
    var before_indices = indices.copy()
    var expected = _coordinate(source, indices)
    _same(Expr[TAKE_ALONG_ROWS].dyad(indices, source), expected)
    for axis in [1, -1]:
        _same(numpy_take_along_axis(source, indices, axis), expected)
    _same(source, before_source)
    _same(indices, before_indices)


def _control(source: Noun, indices: Noun, candidate_ok: Bool, reference_ok: Bool,
             candidate_expected: Noun = Noun(0)) raises:
    var candidate_accepted = False
    var reference_accepted = False
    var coordinate_accepted = False
    var actual = Noun(0)
    var native = Noun(0)
    var expected = Noun(0)
    try:
        actual = Expr[TAKE_ALONG_ROWS].dyad(indices, source)
        candidate_accepted = True
    except:
        pass
    try:
        native = numpy_take_along_axis(source, indices)
        reference_accepted = True
    except:
        pass
    try:
        expected = _coordinate(source, indices)
        coordinate_accepted = True
    except:
        pass
    assert_equal(candidate_accepted, candidate_ok)
    assert_equal(reference_accepted, reference_ok)
    assert_equal(coordinate_accepted, reference_ok)
    if reference_ok:
        _same(native, expected)
        if candidate_ok:
            _same(actual, expected)
    elif candidate_ok:
        _same(actual, candidate_expected)


def main() raises:
    var checks = 0
    var empty_checks = 0
    # Exhaust every caller matrix with entries in [-width, width), not a
    # host-computed gather map: candidate receives this original noun unchanged.
    for rows in range(3):
        for width in range(4):
            for selected in range(3):
                if rows == 0 and width == 0 and selected > 0:
                    continue  # Empty-frame prototype counterexamples below.
                var patterns = 1
                for _ in range(rows * selected):
                    patterns *= 2 * width
                for code in range(patterns):
                    var rest = code
                    var caller = List[Int]()
                    for _ in range(rows * selected):
                        caller.append(rest % (2 * width) - width)
                        rest //= 2 * width
                    var indices = Noun(caller).with_shape([rows, selected])
                    for dtype in [NounDType.BOOL, NounDType.INT, NounDType.FLOAT64]:
                        _check(_source(rows, width, dtype), indices)
                        checks += 1
                        if rows * selected == 0:
                            empty_checks += 1
    assert_equal(checks, 5130)
    assert_equal(empty_checks, 54)
    print(checks, "exhaustive small valid inputs;", empty_checks, "typed-empty inputs")

    var wide_checks = 0
    # Wider selection, non-square rows, row-specific order and duplication;
    # width 12 ensures every Float64 payload fixture is selected at least once.
    for rows in [1, 2, 4]:
        for width in [1, 3, 12]:
            for selected in [0, 1, 5, 17]:
                for pattern in range(4):
                    var caller = List[Int]()
                    for row in range(rows):
                        for column in range(selected):
                            var index = (column * (1 + pattern) + row * 3 + pattern) % width
                            caller.append(index - width if (row + column + pattern) % 2 else index)
                    var indices = Noun(caller).with_shape([rows, selected])
                    for dtype in [NounDType.BOOL, NounDType.INT, NounDType.FLOAT64]:
                        _check(_source(rows, width, dtype), indices)
                        wide_checks += 1
    assert_equal(wide_checks, 432)
    print(wide_checks, "wider/order fixtures (two signed native-axis checks per valid input)")

    var controls = 0
    for dtype in [NounDType.BOOL, NounDType.INT, NounDType.FLOAT64]:
        # Singleton broadcasting, both directions, including 0 with 1. Native
        # and coordinate agree, whereas rank demands equal row frames.
        for rows in [0, 2, 4]:
            for selected in [0, 2]:
                _control(_source(rows, 3, dtype),
                         Noun(List[Int](length=selected, fill=-1)).with_shape([1, selected]), False, True)
                _control(_source(1, 3, dtype),
                         Noun(List[Int](length=rows * selected, fill=0)).with_shape([rows, selected]), False, True)
                controls += 2
        # rank evaluates gather on a synthetic zero index row even though no
        # actual output lane exists. A zero-width source cannot satisfy it.
        for selected in [1, 2]:
            _control(_source(0, 0, dtype), Noun(List[Int]()).with_shape([0, selected]), False, True)
            controls += 1
        var source = _source(2, 3, dtype)
        for invalid in [-4, 3, Int.MIN, Int.MAX]:
            _control(source, Noun(List[Int]([0, invalid])).with_shape([2, 1]), False, False)
            controls += 1
        _control(source, Noun(List[Int]([0, 1, 2])).with_shape([3, 1]), False, False)
        _control(_source(2, 0, dtype), Noun(List[Int]([0, 0])).with_shape([2, 1]), False, False)
        controls += 2
        # gather accepts Bool and near-integral Float64 controls; the public
        # NumPy-facing operation requires Int64, including when empty.
        var selected_pair = _coordinate(source, Noun(List[Int]([0, 1])).with_shape([2, 1]))
        var empty_rows = _coordinate(source, Noun(List[Int]()).with_shape([2, 0]))
        _control(source, Noun(List[Bool]([False, True])).with_shape([2, 1]), True, False, selected_pair)
        _control(source, Noun(List[Float64]([0.0, 1.0])).with_shape([2, 1]), True, False, selected_pair)
        _control(source, Noun(List[Float64]([0.0, 1.000000000000001])).with_shape([2, 1]), True, False, selected_pair)
        _control(source, Noun(List[Float64]()).with_shape([2, 0]), True, False, empty_rows)
        _control(source, Noun(List[Bool]()).with_shape([2, 0]), True, False, empty_rows)
        controls += 5
        for invalid in [0.25, inf[DType.float64](), bitcast[DType.float64](UInt64(0x7ff8000000000042))]:
            _control(source, Noun(List[Float64]([0.0, invalid])).with_shape([2, 1]), False, False)
            controls += 1
        # rank's scalar/frame extension also admits rank-mismatched callers.
        var shared_indices = Noun(List[Int]([2, 0, 2, 0])).with_shape([2, 2])
        _control(source, Noun(List[Int]([2, 0])), True, False, _coordinate(source, shared_indices))
        var column = _coordinate(source, Noun(List[Int]([1, 1])).with_shape([2, 1]))
        _control(source, Noun(1), True, False, column.with_shape([2]))
        controls += 2
    assert_equal(controls, 90)
    print(controls, "admission controls (singleton/prototype/dtype/rank/range)")
