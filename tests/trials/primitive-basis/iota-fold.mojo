"""Compare a signed mixed-radix fold with native monadic iota."""

from std.math import inf, nan
from std.testing import assert_equal, assert_true
from mojj import Noun
from mojj._session import Session, evaluate
from mojj._verb_base import Verb, WHOLE_NOUN_RANK
from mojj.array_modifiers import Rank
from mojj.arrays import Iota
from mojj.nouns import VECTOR_RANK


struct GridCell(Verb):
    @staticmethod
    def monad(source: Noun) raises -> Noun:
        var env = Session()
        env.assign("source", source.copy())
        env.assign("mag", evaluate["shape (abs source) reshape increment 0"](env))
        env.assign("signedExtents", evaluate["mag times 1 minus (plus reflex) (ravel source) less 0"](env))
        env.assign("safe", evaluate["signedExtents times times insert 0 less mag"](env))
        env.assign("controls", evaluate["safe append 0"](env))
        env.assign("offsets", evaluate["((ravel of ((((abs of ((min bind _1) plus (numpy.cumsum of increment of (reshape bind 0) of abs))) of left) times ((times insert) of shape of right)) (plus table) right)) insert) controls"](env))
        env.assign("derived", evaluate["mag reshape offsets"](env))
        return env.lookup("derived")

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        raise Error("monadic trial only")

    @staticmethod
    def describe() -> String:
        return "signed grid cell"

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK


comptime Grid = Rank[GridCell, VECTOR_RANK]


def check(source: Noun) raises:
    var expected = Iota.monad(source)
    var actual = Grid.monad(source)
    assert_true(expected.is_int() and actual.is_int())
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.length(), expected.length())
    for i in range(expected.length()):
        assert_equal(actual.at(i).as_int(), expected.at(i).as_int())


def reject[Op: Verb](source: Noun) raises:
    try:
        _ = Op.monad(source)
    except:
        return
    raise Error("accepted invalid control: " + source.describe())


def invalid(source: Noun) raises:
    reject[Iota](source)
    reject[Grid](source)


def sweep(mut dimensions: List[Int], mut count: Int) raises:
    check(Noun(dimensions.copy()))
    count += 1
    if len(dimensions) < 4:
        for extent in range(-3, 4):
            dimensions.append(extent)
            sweep(dimensions, count)
            _ = dimensions.pop()


def main() raises:
    for extent in range(-5, 6):
        check(Noun(extent))
    check(Noun(False))
    check(Noun(True))
    check(Noun(List[Bool]([True, False, True])))
    check(Noun(List[Bool]()))
    check(Noun(List[Float64]()))
    check(Noun(List[Float64]([-2.0000000000000004, 2.9999999999999996])))
    check(Noun(List[Float64]([-0., 3.])))
    check(Noun(-3.))
    check(Noun(List[Int]([-1, 1, 0, 2, 3])).with_shape([5, 1]))
    check(Noun(List[Int]([0, Int.MAX])))
    check(Noun(List[Int]([-Int.MAX, 0, Int.MAX])))
    check(Noun(List[Int](length=65, fill=-1)))
    check(Noun(List[Int]([2, -3, -3, 2])).with_shape([2, 2]))
    check(Noun(List[Int]()).with_shape([0, 2]))
    check(Noun(List[Int]()).with_shape([3, 0]))
    check(Noun(List[Int]([2, -3, 1, -2])).with_shape([2, 2, 1]))
    invalid(Noun(Int.MIN))
    invalid(Noun(List[Int]([0, Int.MIN])))
    invalid(Noun(List[Int]([Int.MAX, 2])))
    invalid(Noun(Int.MAX))
    invalid(Noun(1.25))
    invalid(Noun(List[Float64]([0., -2.25])))
    invalid(Noun(nan[DType.float64]()))
    invalid(Noun(inf[DType.float64]()))
    var dimensions = List[Int]()
    var count = 0
    sweep(dimensions, count)
    assert_equal(count, 2801)
    print("signed iota controls:", count, "vectors plus scalar, frame, boundary and rejection checks")
