"""Compare rounding and sign words with native results, including fenv flags."""

from std.benchmark import keep
from std.ffi import external_call
from std.memory import bitcast
from std.testing import assert_equal, assert_true

import mojj as jj
from mojj.predicates import MatchHalve
from mojj.verbs import Times


@no_inline
def native[symbol: StringLiteral](y: jj.Noun) raises -> jj.Noun:
    # These are the same scalar calls as the current native _Libm words.
    if y.is_scalar():
        return jj.Noun(external_call[symbol, Float64](y.float_value))
    var data = List[Float64]()
    for x in y.float_values:
        data.append(external_call[symbol, Float64](x))
    return jj.Noun(data^).with_shape(y.dims())


@no_inline
def retain(y: jj.Noun):
    if y.is_scalar():
        keep(y.float_value)
    else:
        for x in y.float_values:
            keep(x)


@no_inline
def check[symbol: StringLiteral, word: StringLiteral, optimize: Bool](
    y: jj.Noun, raised: Int32
) raises:
    var native_before = external_call["prepare_flags", Int32](raised)
    var expected: jj.Noun
    comptime if symbol == "halve":
        expected = MatchHalve.monad(y)
    elif word == "sign":
        expected = Times.monad(y)
    elif word == "numpy.sign":
        expected = jj.numpy_sign(y)
    else:
        expected = native[symbol](y)
    retain(expected)
    var native_after = external_call["read_flags", Int32]()

    var phrase_before = external_call["prepare_flags", Int32](raised)
    var actual = jj.Expr[word, optimize=optimize].monad(y)
    retain(actual)
    var phrase_after = external_call["read_flags", Int32]()

    var context = String(word) + " optimize=" + String(optimize)
    assert_equal(phrase_before, native_before, context)
    assert_equal(phrase_after, native_after, context)
    assert_true(actual.is_float64(), context)
    assert_equal(actual.dims(), expected.dims(), context)
    if actual.is_scalar():
        assert_equal(bitcast[DType.uint64](actual.float_value),
                     bitcast[DType.uint64](expected.float_value), context)
    else:
        for i in range(actual.length()):
            assert_equal(bitcast[DType.uint64](actual.float_values[i]),
                         bitcast[DType.uint64](expected.float_values[i]), context)


def observe(y: jj.Noun) raises:
    for raised in [Int32(0), Int32(1)]:
        comptime for mode in range(2):
            comptime optimize = Bool(mode)
            check["halve", "halve", optimize](y, raised)
            check["halve", "divide bind (1 plus 1)", optimize](y, raised)
            check["sign", "sign", optimize](y, raised)
            check["numpy.sign", "numpy.sign", optimize](y, raised)
            check["ceil", "numpy.ceil", optimize](y, raised)
            check["ceil", "negate of numpy.floor of negate", optimize](y, raised)
            check["trunc", "numpy.trunc", optimize](y, raised)
            check["trunc", "(numpy.floor of numpy.absolute) numpy.copysign right", optimize](y, raised)


def main() raises:
    var atoms = List[Float64]([
        -3.75, -3.5, -3.25, -2., -1.5, -1., -0.75, -0.5, -0.25,
        0.25, 0.5, 0.75, 1., 1.5, 2., 3.25, 3.5, 3.75,
        -4503599627370495.5, 4503599627370495.5,
        -4503599627370496., 4503599627370496.,
    ])
    var bits: List[UInt64] = [
        0, 0x8000000000000000,                         # Both zero signs.
        1, 0x8000000000000001,                         # Least subnormals.
        0x000fffffffffffff, 0x800fffffffffffff,         # Last subnormals.
        0x0010000000000000, 0x8010000000000000,         # Least normals.
        0x3fefffffffffffff, 0xbfefffffffffffff,         # Just below |1|.
        0x3ff0000000000001, 0xbff0000000000001,         # Just above |1|.
        0x7fefffffffffffff, 0xffefffffffffffff,         # Largest finite.
        0x7ff0000000000000, 0xfff0000000000000,         # Infinities.
        0x7ff0000000000035, 0xfff0000000000211,         # Signaling NaNs.
        0x7ff8000000000041, 0xfff8000000000042,         # Quiet NaNs.
    ]
    for value in bits:
        atoms.append(bitcast[DType.float64](value))
    for x in atoms:
        observe(jj.Noun(x))
        observe(jj.Noun(List[Float64]([x])))
        observe(jj.Noun(List[Float64]([x, -1.25, 0., x])).with_shape([2, 2]))
    observe(jj.Noun(atoms.copy()))
    observe(jj.Noun(List[Float64]()).with_shape([2, 0, 3]))
    _ = external_call["prepare_flags", Int32](Int32(0))
    print("Float64 halve, sign and rounding phrases match native result bits and fenv flags.")
