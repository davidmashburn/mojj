"""Evaluate the actual parsed public phrase; native reverse is the oracle."""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_true

from mojj import Expr, Noun
from mojj._syntax import Part, parse
from mojj.arrays import ReverseRotate

comptime RAW = "(((minus bind 1) of tally) minus (iota of tally)) gather right"
comptime REPAIRED = "shape reshape (ravel of ((((minus bind 1) of tally) minus (iota of tally)) gather right))"
comptime Ranked = Expr["(" + REPAIRED + ") rank 1"]
comptime NativeRanked = Expr["reverse rank 1"]
comptime Atomic = Expr["(" + REPAIRED + ") rank 0"]
comptime NativeAtomic = Expr["reverse rank 0"]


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


def check(source: Noun, mut raw_count: Int, mut repaired_count: Int, mut rank_count: Int) raises:
    var expected = ReverseRotate.monad(source)
    if source.rank > 0:
        same(Expr[RAW].monad(source), expected)
        raw_count += 1
    same(Expr[REPAIRED].monad(source), expected)
    repaired_count += 1
    same(Ranked.monad(source), NativeRanked.monad(source))
    same(Atomic.monad(source), NativeAtomic.monad(source))
    rank_count += 2


def fixture(dims: List[Int], mut raw_count: Int, mut repaired_count: Int, mut rank_count: Int) raises:
    var length = 1
    for extent in dims:
        length *= extent
    var ints = List[Int]()
    var floats = List[Float64]()
    var bools = List[Bool]()
    for i in range(length):
        ints.append(i % 11 - 5)
        floats.append(Float64(i % 11 - 5) / 2.0)
        bools.append(i % 3 == 0)
    for source in [Noun(ints).with_shape(dims), Noun(floats).with_shape(dims), Noun(bools).with_shape(dims)]:
        check(source, raw_count, repaired_count, rank_count)


def counterexamples() raises:
    var scalar = Noun(-0.0)
    var raw = Expr[RAW].monad(scalar)
    assert_equal(raw.dims(), List[Int]([1]))
    assert_equal(ReverseRotate.monad(scalar).dims(), List[Int]())
    same(raw, Noun(List[Float64]([-0.0])))
    same(Expr[REPAIRED].monad(scalar), scalar)
    var atomic_raw = Expr["(" + RAW + ") rank 0"].monad(Noun(List[Int]([1, 2])))
    assert_equal(atomic_raw.dims(), List[Int]([2, 1]))
    print("scalar counterexample: raw shape [1], native/repaired shape []; raw rank-0 adds a singleton axis")

    var huge = Noun(List[Bool]()).with_shape([Int.MAX, 0])
    same(ReverseRotate.monad(huge), huge)
    var error: String = ""
    try:
        _ = Expr[REPAIRED].monad(huge)
    except err:
        error = String(err)
    assert_equal(error, "array storage byte count overflows Int")
    print("resource counterexample: native accepts [Int.MAX,0]; phrase rejects iota Int64 storage before allocation")


def main() raises:
    for body in [String(RAW), String(REPAIRED)]:
        var syntax = parse(body)
        assert_equal(syntax.error, "")
        assert_true(syntax.part == Part.VERB)
        print("parsed nodes:", len(syntax.nodes))
    var raw_count = 0
    var repaired_count = 0
    var rank_count = 0
    fixture(List[Int](), raw_count, repaired_count, rank_count)
    for a in range(4):
        fixture(List[Int]([a]), raw_count, repaired_count, rank_count)
        for b in range(4):
            fixture(List[Int]([a, b]), raw_count, repaired_count, rank_count)
            for c in range(4):
                fixture(List[Int]([a, b, c]), raw_count, repaired_count, rank_count)
    var special = Noun(List[Float64]([
        -0.0, 0.0, bitcast[DType.float64](UInt64(0x7ff0000000000001)),
        bitcast[DType.float64](UInt64(0xfff8000000001234)),
        bitcast[DType.float64](UInt64(0x7ff0000000000000)),
        bitcast[DType.float64](UInt64(0xfff0000000000000))]))
    for source in [special.copy(), special.with_shape([2, 3]), special.with_shape([2, 1, 3]),
                   Noun(List[Int]([Int.MIN, Int.MAX]))]:
        check(source, raw_count, repaired_count, rank_count)
    assert_equal(raw_count, 256)
    assert_equal(repaired_count, 259)
    assert_equal(rank_count, 518)
    counterexamples()
    print("passed", raw_count, "raw,", repaired_count, "repaired,", rank_count, "parsed rank-context exact-bit comparisons")
    print("raw description:", Expr[RAW].describe())
    print("repaired description:", Expr[REPAIRED].describe())
