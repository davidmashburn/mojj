"""Compare pairwise extrema, products and sums with native calls, including fenv."""

from std.benchmark import keep
from std.ffi import external_call
from std.memory import bitcast
from std.testing import assert_equal, assert_true

import mojj as jj
from mojj._recipes import _MINIMUM, _NANMIN
from mojj.numpy_arrays import _has_signaling_nan
from mojj.verbs import Plus

comptime SKIP = "((numpy.all of numpy.isnan) gather ((numpy.min of ((numpy.isnan gather (append bind _)) rank 0)) append numpy.min)) of ravel"
comptime ADD_FLOATS = "left minus (negate of right)"
comptime PAIRS = "(numpy.copysign numpy.copysign left) ((numpy.min of append) rank 0) ((numpy.copysign numpy.copysign left) reflex)"


@no_inline
def retain(y: jj.Noun):
    if y.is_scalar():
        keep(y.float_value)
    else:
        for x in y.float_values:
            keep(x)


@no_inline
def check[word: StringLiteral, optimize: Bool](x: jj.Noun, y: jj.Noun, raised: Int32) raises:
    var native_before = external_call["prepare_flags", Int32](raised)
    var expected: jj.Noun
    comptime if word == ADD_FLOATS:
        # Subtraction may propagate a different NaN than native addition.
        expected = jj.Expr[ADD_FLOATS, optimize=False].dyad(x, y)
    elif word == "plus":
        expected = Plus.dyad(x, y)
    elif word == "numpy.add":
        expected = jj.numpy_add(x, y)
    elif word == "numpy.subtract":
        expected = jj.numpy_subtract(x, y)
    elif word == "numpy.divide":
        expected = jj.numpy_divide(x, y)
    elif word == "numpy.multiply":
        expected = jj.numpy_multiply(x, y)
    elif word == "numpy.maximum":
        expected = jj.numpy_maximum(x, y)
    else:
        expected = jj.numpy_minimum(x, y)
    retain(expected)
    var native_after = external_call["read_flags", Int32]()

    var phrase_before = external_call["prepare_flags", Int32](raised)
    var actual = jj.Expr[word, optimize=optimize].dyad(x, y)
    retain(actual)
    var phrase_after = external_call["read_flags", Int32]()

    var context = String(word) + " optimize=" + String(optimize)
    assert_equal(phrase_before, native_before, context)
    # A bare reduction may skip a right signaling NaN after a left NaN.
    # Both names must always keep the native flags, including for that pair.
    if word != PAIRS or not _has_signaling_nan(y):
        assert_equal(phrase_after, native_after, context)
    comptime if word == PAIRS and optimize:
        var written_before = external_call["prepare_flags", Int32](raised)
        var written = jj.Expr[PAIRS, optimize=False].dyad(x, y)
        retain(written)
        var written_after = external_call["read_flags", Int32]()
        assert_equal(phrase_before, written_before, context)
        assert_equal(phrase_after, written_after, context)
    assert_true(actual.is_float64(), context)
    assert_equal(actual.dims(), expected.dims(), context)
    assert_equal(actual.length(), expected.length(), context)
    for i in range(actual.length()):
        assert_equal(bitcast[DType.uint64](actual.at(i).float_value),
                     bitcast[DType.uint64](expected.at(i).float_value), context)


def observe_addition(x: jj.Noun, y: jj.Noun) raises:
    for raised in [Int32(0), Int32(1)]:
        check["plus", False](x, y, raised)
        check["plus", True](x, y, raised)
        if y.is_float64():
            check[ADD_FLOATS, True](x, y, raised)


def observe(x: jj.Noun, y: jj.Noun) raises:
    for raised in [Int32(0), Int32(1)]:
        comptime for mode in range(2):
            comptime optimize = mode == 1
            check[PAIRS, optimize](x, y, raised)
            check["numpy.minimum", optimize](x, y, raised)
            check["numpy.maximum", optimize](x, y, raised)
            check["numpy.multiply", optimize](x, y, raised)
            check["numpy.add", optimize](x, y, raised)
            check["numpy.subtract", optimize](x, y, raised)
            check["numpy.divide", optimize](x, y, raised)


@no_inline
def check_reduction[word: StringLiteral, optimize: Bool](y: jj.Noun, raised: Int32) raises:
    var native_before = external_call["prepare_flags", Int32](raised)
    var expected: jj.Noun
    comptime if word == "numpy.nanmax":
        expected = jj.numpy_nanmax(y)
    else:
        expected = jj.numpy_nanmin(y)
    retain(expected)
    var native_after = external_call["read_flags", Int32]()

    var phrase_before = external_call["prepare_flags", Int32](raised)
    var actual = jj.Expr[word, optimize=optimize].monad(y)
    retain(actual)
    var phrase_after = external_call["read_flags", Int32]()

    var context = String(word) + " optimize=" + String(optimize)
    assert_equal(phrase_before, native_before, context)
    comptime if word == SKIP and optimize:
        var written_before = external_call["prepare_flags", Int32](raised)
        var written = jj.Expr[SKIP, optimize=False].monad(y)
        retain(written)
        var written_after = external_call["read_flags", Int32]()
        assert_equal(phrase_before, written_before, context)
        assert_equal(phrase_after, written_after, context)
    if word != SKIP or not _has_signaling_nan(y):
        assert_equal(phrase_after, native_after, context)
    assert_true(actual.is_float64() and actual.is_scalar(), context)
    assert_equal(bitcast[DType.uint64](actual.float_value),
                 bitcast[DType.uint64](expected.float_value), context)


def observe_reduction(y: jj.Noun) raises:
    for raised in [Int32(0), Int32(1)]:
        comptime for mode in range(2):
            comptime optimize = mode == 1
            check_reduction[SKIP, optimize](y, raised)
            check_reduction["numpy.nanmin", optimize](y, raised)
            check_reduction["numpy.nanmax", optimize](y, raised)


def main() raises:
    comptime assert SKIP == _NANMIN.phrase
    comptime assert PAIRS == _MINIMUM.phrase
    var bits: List[UInt64] = [
        0, 0x8000000000000000,                         # Both zero signs.
        1, 0x8000000000000001,                         # Least subnormals.
        0x3ff0000000000000, 0x3ff0000000000001,         # Adjacent values.
        0xbff0000000000000, 0xbff0000000000001,
        0x7fefffffffffffff, 0xffefffffffffffff,         # Largest finite.
        0x7ff0000000000000, 0xfff0000000000000,         # Infinities.
        0x7ff0000000000035, 0xfff0000000000211,         # Signaling NaNs.
        0x7ff8000000000041, 0xfff8000000000042,         # Quiet NaNs.
    ]
    var atoms = List[Float64]()
    for value in bits:
        atoms.append(bitcast[DType.float64](value))
    for i in range(len(atoms)):
        var signaling = i == 12 or i == 13
        var y = jj.Noun(atoms[i])
        var vector = jj.Noun(List[Float64]([atoms[i]]))
        assert_equal(_has_signaling_nan(y), signaling)
        assert_equal(_has_signaling_nan(vector), signaling)
        observe_reduction(y)
        observe_reduction(vector)
        for x in atoms:
            observe_reduction(jj.Noun(List[Float64]([x, atoms[i]])))
            observe_addition(jj.Noun(x), y)
            observe(jj.Noun(x), y)
            observe(jj.Noun(x), vector)
    var n = len(atoms)
    var row = jj.Noun(atoms.copy()).with_shape([1, n])
    var column = jj.Noun(atoms.copy()).with_shape([n, 1])
    observe_addition(row, row)
    # Exercise the dense Float64 path with overflowing sums and signed zeros.
    var finite = jj.Noun(List[Float64]([atoms[8], atoms[9], -0., 0.])).with_shape([2, 2])
    observe_addition(finite, finite)
    observe_addition(jj.Noun(atoms[8]), finite)
    observe_addition(finite, jj.Noun(-0.))
    var integers = jj.Noun(List[Int]([Int.MIN, Int.MAX, (1 << 53) + 1]))
    observe_addition(integers, jj.Noun(-0.))
    observe_addition(jj.Noun(0.5), integers)
    # An unused integer must not be rounded on an empty frame.
    observe_addition(jj.Noun(Int.MAX), jj.Noun(List[Float64]()))
    observe_addition(jj.Noun(List[Float64]()), jj.Noun(Int.MAX))
    observe_reduction(row)
    observe_reduction(jj.Noun(List[Float64]([atoms[14], 0., atoms[12], -0.])))
    observe(column, row)
    observe(row, column)
    observe(jj.Noun(List[Float64]()).with_shape([0, n]), row)
    # No pairs participate, even for a signaling NaN scalar.
    observe(jj.Noun(atoms[12]), jj.Noun(List[Float64]()))
