"""Bitwise and contextual checks for replacing scientific identity words."""
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun


def same_float_bits(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_float64() and expected.is_float64())
    assert_equal(actual.dims(), expected.dims())
    for i in range(expected.length()):
        assert_equal(
            bitcast[DType.uint64](actual.at(i).as_float()),
            bitcast[DType.uint64](expected.at(i).as_float()),
        )


def compare_identities(source: Noun) raises:
    var real = Expr["numpy.real"].monad(source)
    same_float_bits(real, source)
    same_float_bits(real, Expr["plus"].monad(source))
    same_float_bits(real, Expr["numpy.conjugate"].monad(source))
    same_float_bits(real, Expr["numpy.positive"].monad(source))


def dyad_error[phrase: StringLiteral](source: Noun) -> String:
    try:
        _ = Expr[phrase].dyad(source, source)
    except e:
        return String(e)
    return ""


def main() raises:
    # In particular, a copy must preserve the sign and payload of an sNaN.
    var atoms = List[Float64]()
    for bits in [
        UInt64(0), UInt64(0x8000000000000000), UInt64(1), UInt64(0x7fefffffffffffff),
        UInt64(0x7ff0000000000000), UInt64(0xfff0000000000000),
        UInt64(0xfff8000000000042), UInt64(0x7ff0000000000001),
    ]:
        var atom = bitcast[DType.float64](bits)
        compare_identities(Noun(atom))
        atoms.append(atom)
    var vector = Noun(atoms^)
    var matrix = vector.with_shape([2, 4])
    var empty = Noun(List[Float64]()).with_shape([2, 0, 3])
    for source in [vector.copy(), matrix^, empty^]:
        compare_identities(source)
        same_float_bits(
            Expr["numpy.real rank 1"].monad(source),
            Expr["numpy.conjugate rank 1"].monad(source),
        )
    var real_frames = Expr["shape @ numpy.real"].monad(vector)
    var conjugate_frames = Expr["shape @ numpy.conjugate"].monad(vector)
    assert_true(real_frames.is_int() and conjugate_frames.is_int())
    assert_equal(real_frames.dims(), conjugate_frames.dims())
    assert_equal(real_frames.int_values, conjugate_frames.int_values)
    same_float_bits(
        Expr["numpy.diff of numpy.real"].monad(vector),
        Expr["numpy.diff of numpy.conjugate"].monad(vector),
    )
    for y in [
        Noun(Int.MAX), Noun(List[Int]()), Noun(List[Int]([Int.MIN, 9007199254740993])),
    ]:
        for actual in [
            Expr["numpy.real"].monad(y), Expr["numpy.conjugate"].monad(y),
            Expr["numpy.positive"].monad(y), Expr["plus"].monad(y),
        ]:
            assert_true(actual.is_int() and actual.same_shape(y))
            for i in range(y.length()):
                assert_equal(actual.at(i).as_int(), y.at(i).as_int())
    for y in [Noun(True), Noun(List[Bool]()), Noun(List[Bool]([False, True]))]:
        for actual in [Expr["numpy.real"].monad(y), Expr["plus"].monad(y)]:
            assert_true(actual.is_bool() and actual.same_shape(y))
            for i in range(y.length()):
                assert_equal(actual.at(i).as_bool(), y.at(i).as_bool())
        with assert_raises(contains="Int64 or Float64"):
            _ = Expr["numpy.positive"].monad(y)
        with assert_raises(contains="Int64 or Float64"):
            _ = Expr["numpy.conjugate"].monad(y)
    assert_equal(Expr["numpy.real"].describe(), "numpy.real")
    assert_equal(Expr["numpy.conjugate"].describe(), "numpy.conjugate")
    assert_equal(dyad_error["numpy.real"](vector), "numpy_real requires one argument")
    assert_equal(dyad_error["numpy.conjugate"](vector), "numpy_conjugate requires one argument")

    comptime assert Expr["numpy.real derivative"].ast.error != ""
    comptime assert Expr["numpy.conjugate derivative"].ast.error != ""
    comptime assert Expr["numpy.positive derivative"].ast.error == ""
    assert_equal(Expr["numpy.positive derivative"].monad(Noun(-0.0)).as_float(), 1.0)
    print("identity bits, contexts, and derivative counterexample verified")
