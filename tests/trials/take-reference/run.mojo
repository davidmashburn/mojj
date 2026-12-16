"""Compare shape, dtype, atom bits and rejection text with production take."""

from std.collections import List
from std.math import inf, nan
from std.memory import bitcast
from std.testing import assert_equal, assert_true

from mojj._verb_base import Verb
from mojj.array_modifiers import Rank
from mojj.arrays import Iota, Take
from mojj.nouns import Noun
from mojj.verbs import Insert
from models import ReferenceCell

comptime Lists = Rank[ReferenceCell[False], Int.MAX, 1, Int.MAX]
comptime Coordinates = Rank[ReferenceCell[True], Int.MAX, 1, Int.MAX]


def same(actual: Noun, expected: Noun) raises:
    assert_equal(actual.dims(), expected.dims())
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.length(), expected.length())
    for i in range(expected.length()):
        if expected.is_float64():
            assert_equal(bitcast[DType.uint64](actual.at(i).as_float()),
                         bitcast[DType.uint64](expected.at(i).as_float()))
        elif expected.is_bool():
            assert_equal(actual.at(i).as_bool(), expected.at(i).as_bool())
        else:
            assert_equal(actual.at(i).as_int(), expected.at(i).as_int())


def observe[Op: Verb](counts: Noun, source: Noun, mut result: Noun) -> String:
    try:
        result = Op.dyad(counts, source)
    except err:
        return String(err)
    return ""


def compare[L: Verb = Lists, C: Verb = Coordinates, O: Verb = Take](
    counts: Noun, source: Noun, *, expected_error: String = ""
) raises -> Bool:
    var native = Noun(0)
    var listed = Noun(0)
    var tabulated = Noun(0)
    var error = observe[O](counts, source, native)
    assert_equal(observe[L](counts, source, listed), error)
    assert_equal(observe[C](counts, source, tabulated), error)
    if expected_error:
        assert_equal(error, expected_error)
    if error:
        return False
    same(listed, native)
    same(tabulated, native)
    return True


def anchor(counts: Noun, source: Noun, expected: Noun) raises:
    for result in [Lists.dyad(counts, source), Coordinates.dyad(counts, source), Take.dyad(counts, source)]:
        same(result, expected)


def anchors() raises:
    var vector = Noun(List[Int]([10, 20]))
    anchor(Noun(4), vector, Noun(List[Int]([10, 20, 0, 0])))
    anchor(Noun(-4), vector, Noun(List[Int]([0, 0, 10, 20])))
    anchor(Noun(List[Int]([-3, 4])), Iota.monad(Noun(List[Int]([2, 3]))),
           Noun(List[Int]([0, 0, 0, 0, 0, 1, 2, 0, 3, 4, 5, 0])).with_shape([3, 4]))
    anchor(Noun(List[Int]([2, -3])), Noun(7),
           Noun(List[Int]([0, 0, 7, 0, 0, 0])).with_shape([2, 3]))
    anchor(Noun(2), Noun(List[Bool]()).with_shape([0, 2]),
           Noun(List[Bool](length=4, fill=False)).with_shape([2, 2]))
    anchor(Noun(-3), Noun(-0.0), Noun(List[Float64]([0.0, 0.0, -0.0])))
    anchor(Noun(List[Int]()), Noun(7), Noun(7))


def sweep(source: Noun, prefix: List[Int], mut total: Int, mut accepted: Int) raises:
    total += 1
    accepted += Int(compare(Noun(prefix), source))
    if len(prefix) < 3:
        for count in range(-4, 5):
            var next_counts = prefix.copy()
            next_counts.append(count)
            sweep(source, next_counts, total, accepted)


def boundaries(matrix: Noun) raises:
    for counts in [Noun(True), Noun(List[Bool]([True, False])), Noun(-0.0),
                   Noun(1.0 - 1.0 / 35184372088832.0),
                   Noun(inf[DType.float64]()), Noun(-inf[DType.float64]()),
                   Noun(List[Float64]([-inf[DType.float64](), inf[DType.float64]()]))]:
        assert_true(compare(counts, matrix))
    for value in [0.5, nan[DType.float64](), Float64(Int.MAX)]:
        assert_true(not compare(Noun(value), matrix,
                               expected_error="take/drop requires an integer within Int64 range"))
    assert_true(not compare(Noun(Int.MIN), matrix, expected_error="array extent exceeds Int64 range"))
    assert_true(not compare(Noun(List[Float64]([nan[DType.float64](), 0.0, 0.0])), matrix,
                           expected_error="take/drop count has too many axes"))
    assert_true(not compare(Noun(List[Float64]([Float64(Int.MIN), 0.5])), matrix,
                           expected_error="take/drop requires an integer within Int64 range"))
    assert_true(not compare(Noun(Int.MAX), Noun(1), expected_error="array storage byte count overflows Int"))
    assert_true(not compare(Noun(List[Int]([Int.MAX, 2])), Noun(False),
                           expected_error="shape atom count overflows Int"))

    var huge = Noun(List[Bool]()).with_shape([Int.MAX, 2, 0])
    assert_true(compare(Noun(List[Int]([-1, -1, -1])), huge))
    same(Coordinates.dyad(Noun(List[Int]([-1, -1, -1])), huge),
         Noun(List[Bool]([False])).with_shape([1, 1, 1]))
    assert_true(compare(Noun(0), huge))
    assert_true(compare(Noun(-inf[DType.float64]()), huge))
    assert_true(not compare(Noun(Int.MIN), huge, expected_error="array extent exceeds Int64 range"))
    var dims = List[Int](length=65, fill=1)
    dims[0] = 0
    dims[1] = Int.MAX
    dims[2] = 2
    assert_true(compare(Noun(0), Noun(List[Bool]()).with_shape(dims)))


def frames(matrix: Noun) raises:
    comptime L = Rank[ReferenceCell[False], Int.MAX, 1, 2]
    comptime C = Rank[ReferenceCell[True], Int.MAX, 1, 2]
    comptime O = Rank[Take, Int.MAX, 1, 2]
    var counts = Noun(List[Int]([1, -3])).with_shape([2, 1])
    assert_true(compare(counts, matrix))
    same(Coordinates.dyad(counts, matrix),
         Noun(List[Int]([0, 1, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 2, 3, 4, 5])).with_shape([2, 3, 3]))
    var source = Iota.monad(Noun(List[Int]([2, 2, 3])))
    assert_true(compare[L, C, O](counts, source))
    assert_true(compare[L, C, O](counts, source.with_shape([2, 1, 2, 3])))
    assert_true(not compare[L, C, O](counts, source.with_shape([3, 2, 2]),
                                    expected_error="rank frame agreement failed"))
    assert_true(compare(Noun(List[Int]()).with_shape([0, 1]), matrix))
    assert_true(compare(Noun(List[Int]()).with_shape([0, 2]), matrix))
    assert_true(not compare(Noun(List[Int]()).with_shape([0, 3]), matrix,
                            expected_error="take/drop count has too many axes"))


def insertion[Op: Verb]() raises:
    same(Insert[Op].monad(Noun(List[Int]([2, 7])).with_shape([2, 1])), Noun(List[Int]([7, 0])))
    var diagnostic: String = ""
    try:
        _ = Insert[Op].monad(Noun(List[Int]()))
    except err:
        diagnostic = String(err)
    assert_equal(diagnostic, "Insert identity is unsupported for this verb")


def substitution_limits() raises:
    assert_true(Lists.describe() != Take.describe())
    assert_true(Coordinates.describe() != Take.describe())
    same(Take.monad(Noun(List[Int]([10, 20]))), Noun(10))
    var diagnostic: String = ""
    try:
        _ = Coordinates.monad(Noun(List[Int]([10, 20])))
    except err:
        diagnostic = String(err)
    assert_equal(diagnostic, "experiment requires dyadic take")


def main() raises:
    anchors()
    var matrix = Iota.monad(Noun(List[Int]([2, 3])))
    var floats = Noun(List[Float64]([-0.0, 0.0, bitcast[DType.float64](UInt64(0x7ff0000000000001)),
                                    bitcast[DType.float64](UInt64(0xfff8000000001234)),
                                    inf[DType.float64](), -inf[DType.float64]()])).with_shape([3, 1, 2])
    var total = 0
    var accepted = 0
    for source in [Noun(-0.0), Noun(Int.MIN), Noun(List[Int]([Int.MIN, Int.MAX])), matrix.copy(), floats^,
                   Noun(List[Bool]([True, False, True, True])).with_shape([2, 2]),
                   Noun(List[Bool]()).with_shape([2, 0, 3]), Noun(List[Float64]())]:
        sweep(source, List[Int](), total, accepted)
    boundaries(matrix)
    frames(matrix)
    insertion[Lists]()
    insertion[Coordinates]()
    insertion[Take]()
    substitution_limits()
    print("signed take sweep:", total, "cases,", accepted, "accepted,", total - accepted, "rejected")
    print("passed 7 anchors, 20 boundary cases, 8 frame checks, 2 insertion cases per implementation")
    print("recorded description and monadic substitution counterexamples")
