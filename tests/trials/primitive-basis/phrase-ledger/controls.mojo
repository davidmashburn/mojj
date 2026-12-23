"""Finite phrase replay and adverse controls; no host-generated index controls.

Run after ledger.py --write, with -I phrase-ledger/outputs (see README.md).
"""
from std.collections import List
from std.math import inf
from std.memory import bitcast
from std.testing import assert_equal, assert_true
from mojj import Expr, Noun
from replay import (
    replay_square_reflex, replay_double_reflex, replay_leading_count,
    replay_count_vector_copy, replay_transpose_gather, replay_transpose_take,
    replay_square_atomic, replay_double_atomic, replay_nand_via_and, replay_nor_via_or,
    replay_leading_count_no_append, replay_mean_from_leading_count,
    replay_checked_copy, replay_mean_from_checked_copy,
    replay_copy_uniform_assembly, replay_mean_from_bounded_denominator,
    replay_average_via_transpose, replay_transpose_numpy_alias, replay_transpose_packed, replay_transpose_gather_monad,
    replay_transpose_gather_dyad, replay_transpose_axis_order, replay_transpose_positions,
)


def same(actual: Noun, expected: Noun) -> Bool:
    if actual.dtype != expected.dtype or actual.dims() != expected.dims():
        return False
    if actual.length() != expected.length():
        return False
    if expected.is_scalar():
        if expected.is_int():
            return actual.int_value == expected.int_value
        if expected.is_bool():
            return actual.bool_value == expected.bool_value
        return bitcast[DType.uint64](actual.float_value) == bitcast[DType.uint64](expected.float_value)
    if expected.is_int():
        return actual.int_values == expected.int_values
    if expected.is_bool():
        return actual.bool_values == expected.bool_values
    for i in range(expected.length()):
        if bitcast[DType.uint64](actual.float_values[i]) != bitcast[DType.uint64](expected.float_values[i]):
            return False
    return True


def arithmetic(source: Noun) raises:
    assert_true(same(replay_square_reflex(source), Expr["square"].monad(source)))
    assert_true(same(replay_double_reflex(source), Expr["double"].monad(source)))


def transpose(source: Noun) raises:
    var native = Expr["transpose"].monad(source)
    assert_true(same(replay_transpose_gather(source), native))
    assert_true(same(replay_transpose_take(source), native))


def extended_recipes() raises:
    var numbers = Noun(List[Int]([-4, 2, 7]))
    assert_true(same(replay_square_atomic(numbers), Expr["square"].monad(numbers)))
    assert_true(same(replay_double_atomic(numbers), Expr["double"].monad(numbers)))
    var left_bits = Noun(List[Bool]([True, False, True]))
    var right_bits = Noun(List[Float64]([1.000000000000001, -0.0, 0.0]))
    assert_true(same(replay_nand_via_and(left_bits, right_bits),
                     Expr["nand"].dyad(left_bits, right_bits)))
    assert_true(same(replay_nor_via_or(left_bits, right_bits),
                     Expr["nor"].dyad(left_bits, right_bits)))
    assert_true(same(replay_leading_count_no_append(numbers), Expr["tally"].monad(numbers)))
    assert_true(same(replay_mean_from_leading_count(numbers), Expr["mean"].monad(numbers)))
    var controls = Noun(List[Int]([2, 0, 1]))
    assert_true(same(replay_checked_copy(controls, numbers), Expr["copy"].dyad(controls, numbers)))
    assert_true(same(replay_mean_from_checked_copy(controls, numbers),
                     Expr["mean"].dyad(controls, numbers)))
    assert_true(same(replay_mean_from_bounded_denominator(controls, numbers),
                     Expr["mean"].dyad(controls, numbers)))
    assert_true(same(replay_copy_uniform_assembly(Noun(2), numbers),
                     Expr["copy"].dyad(Noun(2), numbers)))
    var source = Expr["2 1 3 reshape iota 6"].value()
    var native = Expr["transpose"].monad(source)
    assert_true(same(replay_transpose_numpy_alias(source), native))
    assert_true(same(replay_transpose_packed(source), native))
    assert_true(same(replay_transpose_gather_monad(source), native))
    var axes = Noun(List[Int]([-1, 0]))
    var moved = Expr["transpose"].dyad(axes, source)
    assert_true(same(replay_transpose_gather_dyad(axes, source), moved))
    assert_true(same(replay_transpose_axis_order(axes, source), moved))
    assert_true(same(replay_transpose_positions(axes, source), moved))
    var values = Noun(List[Float64]([1e16, 1., -1e16, 2.])).with_shape([2, 2])
    assert_true(same(replay_average_via_transpose(values), Expr["numpy.average"].monad(values)))
    print("expanded ledger: 17 exact comparisons across the added recipe bodies")


def main() raises:
    # The comparator must distinguish cases printed output can conceal.
    assert_true(not same(Noun(3), Noun(4)))
    assert_true(not same(Noun(True), Noun(False)))
    assert_true(not same(Noun(List[Int]()), Noun(List[Float64]())))
    assert_true(not same(Noun(-0.0), Noun(0.0)))
    assert_true(not same(Noun(List[Int]()).with_shape([2, 0]),
                         Noun(List[Int]()).with_shape([0, 2])))
    assert_true(not same(Noun(bitcast[DType.float64](UInt64(0x7ff8000000000001))),
                         Noun(bitcast[DType.float64](UInt64(0x7ff8000000000002)))))

    arithmetic(Noun(True))
    arithmetic(Noun(False))
    arithmetic(Noun(7))
    arithmetic(Noun(-3))
    arithmetic(Noun(1.5))
    arithmetic(Noun(-0.0))
    arithmetic(Noun(List[Bool]([True, False])))
    arithmetic(Noun(List[Int]([-2, 0, 3])))
    arithmetic(Noun(List[Float64]([-0.0, 0.0, -1.5, 2.25])))
    arithmetic(Noun(List[Bool]()))
    arithmetic(Noun(List[Int]()))
    arithmetic(Noun(List[Float64]()))
    # Outcome agreement is weaker than diagnostic agreement.
    var overflow_failures = 0
    var square_error = String()
    var times_error = String()
    try:
        _ = Expr["square"].monad(Noun(Int.MAX))
    except e:
        square_error = String(e)
        overflow_failures += 1
    try:
        _ = replay_square_reflex(Noun(Int.MAX))
    except e:
        times_error = String(e)
        overflow_failures += 1
    try:
        _ = Expr["double"].monad(Noun(Int.MAX))
    except:
        overflow_failures += 1
    try:
        _ = replay_double_reflex(Noun(Int.MAX))
    except:
        overflow_failures += 1
    assert_equal(overflow_failures, 4)
    assert_true(square_error != times_error)

    var tally_checks = 0
    for source in [Noun(True), Noun(7), Noun(-0.0)]:
        assert_true(same(replay_leading_count(source), Expr["tally"].monad(source)))
        tally_checks += 1
    for length in range(4):
        var ints = List[Int]()
        var floats = List[Float64]()
        var bools = List[Bool]()
        for i in range(length):
            ints.append(i - 3)
            floats.append(Float64(i) - 0.5)
            bools.append(i % 2 == 0)
        for source in [Noun(ints^), Noun(floats^), Noun(bools^)]:
            assert_true(same(replay_leading_count(source), Expr["tally"].monad(source)))
            tally_checks += 1

    var specials = List[Float64]([
        -0.0, 0.0, -1.5, 2.25, inf[DType.float64](), -inf[DType.float64](),
        bitcast[DType.float64](UInt64(0x7ff8000000005678)),
        bitcast[DType.float64](UInt64(0x7ff0000000001234)), 4.5,
    ])
    var transpose_checks = 0
    var nonempty_take_checks = 0
    var empty_take_matches = 0
    for height in range(4):
        for width in range(4):
            var dims = List[Int]([height, width])
            var ints = List[Int]()
            var floats = List[Float64]()
            var bools = List[Bool]()
            for i in range(height * width):
                ints.append(i - 3)
                floats.append(specials[i])
                bools.append(i % 3 == 0)
            for source in [Noun(ints^).with_shape(dims), Noun(floats^).with_shape(dims),
                           Noun(bools^).with_shape(dims)]:
                assert_true(same(replay_leading_count(source), Expr["tally"].monad(source)))
                tally_checks += 1
                transpose(source)
                transpose_checks += 1
                if height * width != 0:
                    nonempty_take_checks += 1
                else:
                    empty_take_matches += 1
    assert_equal(tally_checks, 63)
    assert_equal(transpose_checks, 48)
    assert_equal(nonempty_take_checks, 27)
    assert_equal(empty_take_matches, 21)

    # dot sugar must retain the dot conjunction as well as insert and the dyads.
    var x = Noun(List[Int]([1, 2, 3]))
    var y = Noun(List[Int]([4, 5, 6]))
    assert_true(same(Expr["dot"].dyad(x, y), Expr["+/ . *"].dyad(x, y)))
    assert_true(same(Expr["sum"].monad(x), Expr["plus insert"].monad(x)))
    assert_true(same(Expr["mean"].monad(x), Expr["sum divide tally"].monad(x)))
    assert_true(same(Expr["$"].monad(x), Expr["shape"].monad(x)))
    assert_true(same(Expr["curtail"].monad(x), Noun(List[Int]([1, 2]))))
    var ones = Noun(List[Float64]([1.0, 1.0, 1.0]))
    var values = Noun(List[Float64]([1.0, 2.0, 3.0]))
    assert_true(same(Expr["numpy.average"].dyad(values, ones), Noun(2.0)))
    assert_true(Expr["1:"].monad(x).is_bool())
    assert_true(Expr["1.0:"].monad(x).is_float64())

    # Bounded-copy success and two concrete failures of full-domain substitution.
    var rows = Noun(List[Int]([10, 20, 30]))
    var counts = Noun(List[Int]([2, 0, 1]))
    assert_true(same(replay_count_vector_copy(counts, rows), Expr["copy"].dyad(counts, rows)))
    var rejected = 0
    for bad in [Noun(List[Int]([1, 0])), Noun(List[Int]([-1, 2]))]:
        var source = rows.copy() if bad.int_values[0] == 1 else Noun(List[Int]([10, 20]))
        _ = replay_count_vector_copy(bad, source)
        try:
            _ = Expr["copy"].dyad(bad, source)
        except:
            rejected += 1
    assert_equal(rejected, 2)
    var boolean_rejected = False
    try:
        _ = Expr["nand"].dyad(Noun(1), Noun(2))
    except:
        boolean_rejected = True
    assert_true(boolean_rejected)
    # A total scalar order expression cannot reproduce that rejection.
    _ = Expr["less"].dyad(Noun(1), Noun(2))

    print("arithmetic: 24 successful comparisons, 4 overflow rejections; diagnostics differ")
    print("tally:", tally_checks, "exact dense-noun comparisons")
    print("transpose gather and take:", transpose_checks, "exact comparisons each")
    print("take domain:", nonempty_take_checks, "nonempty and", empty_take_matches, "empty inputs")
    print("adverse controls: comparator sensitivity, copy length/negative counts, Boolean rejection")
    print("registry examples: dot, sum, mean, shape monad, curtail monad, average dyad, literal dtypes")
    extended_recipes()
