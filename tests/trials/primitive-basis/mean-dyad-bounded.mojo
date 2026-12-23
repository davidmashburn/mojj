"""Mean-specific bit, error order, rank, and extent controls."""

from std.math import inf, isnan
from std.memory import bitcast
from std.sys import size_of
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun
from mojj._verb_base import Verb, WHOLE_NOUN_RANK
from mojj.array_modifiers import Rank
from mojj.verbs import Divide, Fork, Insert, Plus

from mean_dyad_recipe import bounded_denominator, legacy_denominator


struct Denominator[bounded: Bool](Verb):
    @staticmethod
    def monad(y: Noun) raises -> Noun:
        raise Error("mean denominator requires two arguments")

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        comptime if Self.bounded:
            return bounded_denominator(x, y)
        else:
            return legacy_denominator(x, y)

    @staticmethod
    def describe() -> String:
        return "staged mean denominator"

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK


comptime Bounded = Fork[Insert[Plus], Divide, Rank[Denominator[True], Int.MAX, 1, Int.MAX]]
comptime Legacy = Fork[Insert[Plus], Divide, Rank[Denominator[False], Int.MAX, 1, Int.MAX]]
comptime WrongRank = Rank[Fork[Insert[Plus], Divide, Denominator[True]], Int.MAX, 1, Int.MAX]


def same(actual: Noun, expected: Noun) raises:
    assert_true(actual.is_float64() and expected.is_float64())
    assert_equal(actual.dims(), expected.dims())
    for index in range(expected.length()):
        assert_equal(bitcast[DType.uint64](actual.at(index).as_float()),
                     bitcast[DType.uint64](expected.at(index).as_float()))


def check(x: Noun, y: Noun, dims: List[Int]) raises -> Noun:
    var native = Expr["mean"].dyad(x, y)
    assert_equal(native.dims(), dims)
    same(Bounded.dyad(x, y), native)
    same(Legacy.dyad(x, y), native)
    return native^


def rejected(x: Noun, y: Noun, native_error: String, bounded_error: String) raises:
    with assert_raises(contains=native_error):
        _ = Expr["mean"].dyad(x, y)
    with assert_raises(contains=bounded_error):
        _ = Bounded.dyad(x, y)
    with assert_raises():
        _ = Legacy.dyad(x, y)


def rank_and_values() raises:
    var x = Noun(List[Int]([0, 2, 1, 0])).with_shape([2, 2])
    var y = Noun(List[Int]([2, 5]))
    var padded = check(x, y, [2, 2, 2])
    same(padded, Noun(List[Float64]([0.4, 1.0, 0.8, 1.4, 1.5, 3.0, inf[DType.float64](), inf[DType.float64]()])).with_shape([2, 2, 2]))
    with assert_raises(contains="shape agreement failed"):
        _ = WrongRank.dyad(x, y)
    with assert_raises(contains="gather index out of range"):
        _ = Divide.dyad(Insert[Plus].dyad(x, y), legacy_denominator(x, y))
    var rank_three = x.with_shape([1, 2, 2])
    _ = check(rank_three, y, [1, 2, 2, 2])
    same(Rank[Bounded, Int.MAX, 2, Int.MAX].dyad(rank_three, y),
         Expr["mean rank _ 2 _"].dyad(rank_three, y))

    var square = Noun(List[Int]([3, 5, 7, 11])).with_shape([2, 2])
    _ = check(Noun(List[Int]([2, 0])), square, [2, 2, 2])
    var cube = Noun(List[Bool]([True, False, False, True, False, True, True, False])).with_shape([2, 2, 2])
    _ = check(Noun(List[Int]([0, 2])), cube, [2, 2, 2, 2])

    comptime Old = Expr["(plus insert) divide (((plus insert of ((plus insert prefix) (less_equal table) (iota of (plus insert)))) of left) gather right)"]
    _ = check(Noun(1), square, [2, 2])
    with assert_raises(contains="shape agreement failed"):
        _ = Old.dyad(Noun(1), square)

    var atom = Noun(-2.0)
    var replicated = check(Noun(List[Int]([0, 2, 1])), atom, [3])
    same(replicated, Noun(List[Float64]([1.0, -0.0, 0.5])))
    _ = check(Noun(3), atom, [3])
    var zero = check(Noun(4), Noun(-0.0), [4])
    assert_equal(zero.at(0).as_float(), -inf[DType.float64]())
    var payload = bitcast[DType.float64](UInt64(0x7ff8000000000123))
    var exceptional = check(Noun(List[Int]([2, 0])), Noun(List[Float64]([payload, -0.0])), [2, 2])
    assert_true(isnan(exceptional.at(0).as_float()))
    var other_payload = bitcast[DType.float64](UInt64(0xfff8000000000456))
    _ = check(Noun(List[Int]([0, 2])), Noun(List[Float64]([payload, other_payload])), [2, 2])


def empty_and_tolerant() raises:
    var empty = Noun(List[Bool]())
    _ = check(Noun(Int.MAX), empty.with_shape([0, Int.MAX, Int.MAX]), [0, Int.MAX, Int.MAX])
    _ = check(Noun(1), empty.with_shape([Int.MAX, 0]), [Int.MAX, 0])
    _ = check(empty.with_shape([2, 0]), empty, [2, 0, 0])
    _ = check(empty.with_shape([0, 0]), empty.with_shape([0, 0]), [0, 0, 0, 0])
    _ = check(empty.with_shape([0, 0, 0]), Noun(9), [0, 0, 0])
    rejected(empty.with_shape([0, 2]), empty, "copy count and item lengths disagree", "gather index out of range")
    rejected(Noun(List[Int]([0, 2])), empty.with_shape([2, 0]), "shape agreement failed", "shape agreement failed")

    var y = Noun(List[Float64]([4.0, -0.0]))
    var near = Noun(List[Float64]([2.0000000000001, 0.0]))
    var observed = check(near, y, [2, 2])
    assert_true(observed.at(1).as_float() > 0.5)
    rejected(Noun(List[Float64]([2.0000000000002, 0.0])), y,
             "copy requires an integer", "reshape requires an integer")
    rejected(Noun(inf[DType.float64]()), y, "copy requires an integer", "reshape requires an integer")
    rejected(Noun(Float64(Int.MAX)), y, "copy requires an integer", "reshape requires an integer")


def order_and_extent() raises:
    rejected(Noun(List[Int]([-1, Int.MAX])), Noun(List[Int]([1, 0])),
             "Int overflow in addition", "Int overflow in addition")
    rejected(Noun(List[Int]([Int.MAX - 1, 2])), Noun(List[Int]([0, 0])),
             "Int overflow in copy", "Int overflow in addition")
    var empty = Noun(List[Bool]())
    rejected(Noun(Int.MAX), empty.with_shape([3, 0]),
             "copy result exceeds Int64 range", "Int overflow in multiplication")

    var first_unrepresentable_position_count = Int.MAX // size_of[Int]() + 1
    assert_equal(size_of[Int](), size_of[Float64]())
    assert_true(first_unrepresentable_position_count <= Int.MAX // size_of[Bool]())
    var counts = Noun(List[Int]([first_unrepresentable_position_count, 0]))
    var flags = Noun(List[Bool]([True, False]))
    with assert_raises(contains="gather index out of range"):
        _ = Bounded.dyad(counts, flags)
    with assert_raises(contains="array storage byte count overflows Int"):
        _ = Legacy.dyad(counts, flags)
    # Same leading shapes with allocated atom counts of zero. Exercise native
    # agreement without trying to materialize the actual huge Bool copy.
    rejected(Noun(List[Int]([3, 0, -1, 3])).with_shape([2, 2]), flags,
             "copy counts must be nonnegative", "gather index out of range")
    rejected(counts, empty.with_shape([2, 0]),
             "shape agreement failed", "gather index out of range")


def compare(x: Noun, y: Noun) raises -> Int:
    var expected: Noun
    try:
        expected = Expr["mean"].dyad(x, y)
    except:
        with assert_raises():
            _ = Bounded.dyad(x, y)
        return 0
    same(Bounded.dyad(x, y), expected)
    return 1


def sweep() raises:
    var accepted = 0
    var cases = 0
    for n in range(6):
        var values = List[Float64]()
        var flags = List[Bool]()
        for i in range(n):
            values.append(Float64(i) if i else -0.0)
            flags.append(i % 2 == 0)
        var sources = List[Noun]()
        sources.append(Noun(-0.0))
        sources.append(Noun(values^))
        sources.append(Noun(flags^))
        sources.append(Noun(List[Int]()).with_shape([n, 0]))
        for index in range(len(sources)):
            ref y = sources[index]
            for q in range(-1, 4):
                accepted += compare(Noun(q), y)
                cases += 1
            for code in range(3 ** n):
                var digits = code
                var controls = List[Int]()
                for _ in range(n):
                    controls.append(digits % 3)
                    digits //= 3
                accepted += compare(Noun(controls^), y)
                cases += 1
    assert_equal(cases, 1576)
    assert_equal(accepted, 298)
    print("Mean sweep:", accepted, "accepted,", cases - accepted, "rejected")


def split_bounds() raises:
    # Exercise the same rounded cut without constructing an enormous vector.
    var odd = Noun((1 << 45) + 1)
    assert_equal(Int(Expr["floor of halve"].monad(odd).as_float()), (1 << 44) + 1)
    comptime limit = 1 << 58
    for shift in range(60):
        var base = 1 << shift
        for delta in range(-128, 129):
            var n = base + delta
            if n < 0 or n > 2 * limit:
                continue
            var cut = Int(Expr["floor of halve"].monad(Noun(n)).as_float())
            assert_true(0 <= cut and cut <= n and cut <= limit and n - cut <= limit)
    print("Split widths fit through 2^59 counts near each power of two")


def main() raises:
    assert_equal(Bounded.left_rank(), WHOLE_NOUN_RANK)
    assert_equal(Bounded.right_rank(), WHOLE_NOUN_RANK)
    split_bounds()
    sweep()
    rank_and_values()
    print("Rank placement, padded values, square/cube agreement, and scalar bits passed")
    empty_and_tolerant()
    print("Empty ranks, extreme zero-width metadata, and tolerant controls passed")
    order_and_extent()
    print("Numerator-first overflow and staged leading-extent guard passed")
