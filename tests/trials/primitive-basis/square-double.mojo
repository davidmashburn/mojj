"""Replay the square/double phrases against exact dense-noun observations."""

from std.collections import List
from std.math import isinf
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import ArrayGrad, Bindings, Expr, Noun


comptime SELF_PRODUCT = "times reflex"
comptime SELF_SUM = "plus reflex"
comptime RANKED_PRODUCT = "(times reflex) bind plus"
comptime RANKED_SUM = "(plus reflex) bind plus"
comptime NAND_VIA_AND = "complement of and"
comptime NOR_VIA_OR = "complement of or"


def same(actual: Noun, expected: Noun) raises:
    assert_equal(actual.dtype.describe(), expected.dtype.describe())
    assert_equal(actual.rank, expected.rank)
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.length(), expected.length())
    for i in range(expected.length()):
        var left = actual.at(i)
        var right = expected.at(i)
        if expected.is_float64():
            assert_equal(bitcast[DType.uint64](left.as_float()),
                         bitcast[DType.uint64](right.as_float()))
        elif expected.is_bool():
            assert_equal(left.as_bool(), right.as_bool())
        else:
            assert_equal(left.as_int(), right.as_int())


def monad_error[phrase: StringLiteral](source: Noun) -> String:
    try:
        _ = Expr[phrase].monad(source)
    except e:
        return String(e)
    return ""


def dyad_error[phrase: StringLiteral](left: Noun, right: Noun) -> String:
    try:
        _ = Expr[phrase].dyad(left, right)
    except e:
        return String(e)
    return ""


def arithmetic[target: StringLiteral, candidate: StringLiteral,
               ranked: StringLiteral](source: Noun) raises -> Bool:
    var expected = Noun(False)
    var error = ""
    try:
        expected = Expr[target].monad(source)
    except e:
        error = String(e)
    if error != "":
        assert_true("Int overflow" in error)
        assert_true("Int overflow" in monad_error[candidate](source))
        assert_true("Int overflow" in monad_error[ranked](source))
        return False
    same(Expr[candidate].monad(source), expected)
    same(Expr[ranked].monad(source), expected)
    return True


def boolean[target: StringLiteral, candidate: StringLiteral](
    left: Noun, right: Noun
) raises -> Bool:
    var expected = Noun(False)
    var error = ""
    try:
        expected = Expr[target].dyad(left, right)
    except e:
        error = String(e)
    if error != "":
        assert_equal(dyad_error[candidate](left, right), error)
        return False
    same(Expr[candidate].dyad(left, right), expected)
    return True


def arithmetic_fixtures() raises -> List[Noun]:
    var sources: List[Noun] = [Noun(False), Noun(True)]
    var ints = List[Int]([
        Int.MIN, Int.MIN // 2 - 1, Int.MIN // 2, -3_037_000_500,
        -3_037_000_499, -1, 0, 1, 3_037_000_499, 3_037_000_500,
        Int.MAX // 2, Int.MAX // 2 + 1, Int.MAX,
    ])
    for value in ints:
        sources.append(Noun(value))
        sources.append(Noun(List[Int]([0, 1, value, -1])).with_shape([2, 2]))

    var bits: List[UInt64] = [
        0x0000000000000000, 0x8000000000000000,  # signed zeros
        0x0000000000000001, 0x8000000000000001,  # signed minimum subnormals
        0x000fffffffffffff, 0x0010000000000000,  # normal/subnormal boundary
        0x7fefffffffffffff, 0xffefffffffffffff,  # signed maximum finite values
        0x7ff0000000000000, 0xfff0000000000000,  # infinities
        0x7ff8000000000001, 0xfff8000000005678,  # quiet NaNs
        0x7ff0000000001234, 0xfff0000000009abc,  # signaling NaNs
    ]
    var state = UInt64(0xf0eb5bd8c7c4107f)
    for _ in range(1024):
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        bits.append(state)
    for raw in bits:
        var value = bitcast[DType.float64](raw)
        sources.append(Noun(value))
        # Exercise every SIMD lane and the scalar tail of the native double.
        sources.append(Noun(List[Float64]([value, value, value, value, value])))

    sources.append(Noun(List[Float64]([-0.0, 1.5, -2.25, 3.0])).with_shape([1, 2, 2]))
    sources.append(Noun(List[Bool]([True, False, False, True])).with_shape([2, 1, 2]))
    sources.append(Noun(List[Int]([-1, 2, 3, 4])).with_shape([1, 4, 1]))
    for dims in [List[Int]([0]), List[Int]([2, 0]), List[Int]([0, 2]),
                 List[Int]([2, 0, 3]), List[Int]([Int.MAX, Int.MAX, 0])]:
        sources.append(Noun(List[Bool]()).with_shape(dims))
        sources.append(Noun(List[Int]()).with_shape(dims))
        sources.append(Noun(List[Float64]()).with_shape(dims))
    return sources^


def boolean_fixtures() raises -> List[Noun]:
    var sources: List[Noun] = [
        Noun(False), Noun(True), Noun(0), Noun(1), Noun(-1), Noun(2), Noun(Int.MAX),
        Noun(0.0), Noun(-0.0), Noun(1.0), Noun(1.0e-20),
        # Floats immediately inside, on, and outside both comparison boundaries.
        Noun(bitcast[DType.float64](UInt64(0x3feffffffffffe01))),
        Noun(bitcast[DType.float64](UInt64(0x3feffffffffffe00))),
        Noun(bitcast[DType.float64](UInt64(0x3feffffffffffdff))),
        Noun(bitcast[DType.float64](UInt64(0x3ff00000000000ff))),
        Noun(bitcast[DType.float64](UInt64(0x3ff0000000000100))),
        Noun(bitcast[DType.float64](UInt64(0x3ff0000000000101))),
        Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000))),
        Noun(bitcast[DType.float64](UInt64(0xfff0000000000000))),
        Noun(bitcast[DType.float64](UInt64(0x7ff8000000001234))),
        Noun(bitcast[DType.float64](UInt64(0xfff0000000005678))),
    ]
    sources.append(Noun(List[Bool]([True, False])))
    sources.append(Noun(List[Int]([0, 1])))
    sources.append(Noun(List[Float64]([1.000000000000001, -0.0])))
    sources.append(Noun(List[Int]([0, 3])))
    sources.append(Noun(List[Int]([1, 0, 1])))
    sources.append(Noun(List[Bool]([True, False, True, False])).with_shape([2, 2]))
    sources.append(Noun(List[Int]([1, 0, 0, 1])).with_shape([2, 2]))
    sources.append(Noun(List[Float64]([1.0, -0.0, 1.0, 0.0])).with_shape([2, 2]))
    sources.append(Noun(List[Int]([1, 0, 0, 2])).with_shape([2, 2]))
    sources.append(Noun(List[Bool]([True, False, False, True])).with_shape([2, 2, 1]))
    for dims in [List[Int]([0]), List[Int]([2, 0]), List[Int]([0, 2]),
                 List[Int]([2, 2, 0]), List[Int]([Int.MAX, Int.MAX, 0])]:
        sources.append(Noun(List[Bool]()).with_shape(dims))
        sources.append(Noun(List[Int]()).with_shape(dims))
        sources.append(Noun(List[Float64]()).with_shape(dims))
    return sources^


def contexts() raises:
    var bits = Noun(List[Int]([1, 0]))
    var empty = Noun(List[Float64]())
    var shape_of_atoms = Noun(List[Int]()).with_shape([2, 0])
    var vector_shape = Noun(List[Int]([2]))

    same(Expr["shape atop square"].monad(bits), shape_of_atoms)
    same(Expr["shape atop double"].monad(bits), shape_of_atoms)
    same(Expr["shape atop (times reflex)"].monad(bits), vector_shape)
    same(Expr["shape atop (plus reflex)"].monad(bits), vector_shape)
    same(Expr["shape atop ((times reflex) bind plus)"].monad(bits), shape_of_atoms)
    same(Expr["shape atop ((plus reflex) bind plus)"].monad(bits), shape_of_atoms)

    same(Expr["shape atop square"].dyad(bits, bits), shape_of_atoms)
    same(Expr["shape atop double"].dyad(bits, bits), shape_of_atoms)
    same(Expr["shape atop (complement of and)"].dyad(bits, bits), vector_shape)
    same(Expr["shape atop (complement of or)"].dyad(bits, bits), vector_shape)
    same(Expr["shape atop (complement atop and)"].dyad(bits, bits), shape_of_atoms)
    same(Expr["shape atop (complement atop or)"].dyad(bits, bits), shape_of_atoms)
    same(Expr["square"].dyad(Noun(3), empty), Noun(List[Bool]()))
    same(Expr["double"].dyad(empty, Noun(3)), Noun(List[Bool]()))
    with assert_raises(contains="Boolean operation requires values of 0 or 1"):
        _ = Expr["complement atop and"].dyad(Noun(3), empty)
    with assert_raises(contains="Boolean operation requires values of 0 or 1"):
        _ = Expr["complement atop or"].dyad(empty, Noun(3))

    with assert_raises(contains="nand has no empty insertion identity"):
        _ = Expr["square insert"].monad(empty)
    with assert_raises(contains="nor has no empty insertion identity"):
        _ = Expr["double insert"].monad(empty)
    with assert_raises(contains="Insert identity is unsupported for this verb"):
        _ = Expr["(complement of and) insert"].monad(empty)
    with assert_raises(contains="Insert identity is unsupported for this verb"):
        _ = Expr["(complement of or) insert"].monad(empty)

    var overflow = Noun(Int.MAX)
    assert_equal(monad_error["square"](overflow), "Int overflow in square")
    assert_equal(monad_error[SELF_PRODUCT](overflow), "Int overflow in multiplication")
    assert_equal(monad_error["double"](overflow), "Int overflow in double")
    assert_equal(monad_error[SELF_SUM](overflow), "Int overflow in addition")

    # Writing out the repeated argument also changes reverse-mode arithmetic.
    var env = Bindings()
    env.assign("x", Noun(1.0e308))
    var seed = Noun(0.25)
    var square = ArrayGrad["square x"].pullback(env, seed)
    var product = ArrayGrad["x times x"].pullback(env, seed)
    assert_true(isinf(square.lookup("x").as_float()))
    same(product.lookup("x"), Noun(5.0e307))


def main() raises:
    var monads = arithmetic_fixtures()
    var squares = 0
    var doubles = 0
    for i in range(len(monads)):
        ref source = monads[i]
        squares += Int(arithmetic["square", SELF_PRODUCT, RANKED_PRODUCT](source))
        doubles += Int(arithmetic["double", SELF_SUM, RANKED_SUM](source))
    var dyads = boolean_fixtures()
    var nands = 0
    var nors = 0
    for i in range(len(dyads)):
        for j in range(len(dyads)):
            ref left = dyads[i]
            ref right = dyads[j]
            nands += Int(boolean["square", NAND_VIA_AND](left, right))
            nors += Int(boolean["double", NOR_VIA_OR](left, right))

    assert_equal(squares, len(monads) - 16)
    assert_equal(doubles, len(monads) - 8)
    assert_equal(nands, nors)
    contexts()
    print("square monad:", squares, "exact successes per phrase and", len(monads) - squares, "overflow inputs")
    print("double monad:", doubles, "exact successes per phrase and", len(monads) - doubles, "overflow inputs")
    print("each dyad:", nands, "exact successes and", len(dyads) * len(dyads) - nands, "matching errors")
    print("context controls: rank, empty-frame prototypes, empty insertion diagnostics, and reverse-mode overflow")
