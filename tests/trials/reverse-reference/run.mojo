"""Bounded exact comparisons with production monadic reverse and its rank adapter."""

from std.collections import List
from std.math import inf
from std.memory import bitcast
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

from mojj._atomic import _empty
from mojj._verb_base import Verb
from mojj.array_modifiers import Rank, rank_monad
from mojj.arrays import Iota, ReverseRotate, _append_atom
from mojj.nouns import Noun, NounDType, shape_size
from models import ReferenceCell

comptime Lists = ReferenceCell[False]
comptime Coordinates = ReferenceCell[True]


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


def compare(source: Noun, cell_rank: Int) raises:
    var native = rank_monad[ReverseRotate](source, cell_rank)
    var listed = rank_monad[Lists](source, cell_rank)
    var tabulated = rank_monad[Coordinates](source, cell_rank)
    same(listed, native)
    same(tabulated, native)
    assert_equal(native.dims(), source.dims())
    assert_true(native.dtype == source.dtype)
    # The involution check includes framed execution and exact float bits.
    same(rank_monad[Lists](listed, cell_rank), source)
    same(rank_monad[Coordinates](tabulated, cell_rank), source)
    same(rank_monad[ReverseRotate](native, cell_rank), source)


def anchor(source: Noun, expected: Noun, cell_rank: Int) raises:
    same(rank_monad[Lists](source, cell_rank), expected)
    same(rank_monad[Coordinates](source, cell_rank), expected)
    same(rank_monad[ReverseRotate](source, cell_rank), expected)


def anchors() raises:
    var matrix = Iota.monad(Noun(List[Int]([2, 3])))
    anchor(matrix, Noun(List[Int]([3, 4, 5, 0, 1, 2])).with_shape([2, 3]), 2)
    anchor(matrix, Noun(List[Int]([2, 1, 0, 5, 4, 3])).with_shape([2, 3]), 1)
    anchor(matrix, matrix, 0)
    var cube = Iota.monad(Noun(List[Int]([2, 3, 4])))
    anchor(cube, Noun(List[Int]([8, 9, 10, 11, 4, 5, 6, 7, 0, 1, 2, 3,
                               20, 21, 22, 23, 16, 17, 18, 19, 12, 13, 14, 15])).with_shape([2, 3, 4]), 2)
    var empty = Noun(List[Bool]()).with_shape([0, 2])
    anchor(empty, empty, 2)
    anchor(Noun(-0.0), Noun(-0.0), 0)


def fixture(dtype: NounDType, dims: List[Int]) raises -> Noun:
    var output = _empty(dtype)
    var float_atoms = List[Float64]([
        -0.0, 0.0, bitcast[DType.float64](UInt64(0x7ff0000000000001)),
        bitcast[DType.float64](UInt64(0xfff8000000001234)),
        inf[DType.float64](), -inf[DType.float64](),
        bitcast[DType.float64](UInt64(1)), bitcast[DType.float64](UInt64(0x8000000000000001)),
    ])
    for i in range(shape_size(dims)):
        if dtype == NounDType.INT:
            _append_atom(output, Noun(Int.MIN if i == 0 else Int.MAX if i == 1 else i - 7))
        elif dtype == NounDType.FLOAT64:
            _append_atom(output, Noun(float_atoms[i % len(float_atoms)]))
        else:
            _append_atom(output, Noun(i % 3 == 1))
    output.set_shape(dims)
    return output^


def shapes(dims: List[Int], mut sources: Int, mut cases: Int) raises:
    for dtype in [NounDType.INT, NounDType.FLOAT64, NounDType.BOOL]:
        var source = fixture(dtype, dims)
        sources += 1
        # Cell rank r-a reverses source axis a; cell rank zero is identity.
        for cell_rank in range(len(dims) + 1):
            compare(source, cell_rank)
            cases += 1
    if len(dims) < 4:
        for extent in range(4):
            var next_dims = dims.copy()
            next_dims.append(extent)
            shapes(next_dims, sources, cases)


def static_rank[M: Int](source: Noun) raises:
    comptime L = Rank[Lists, M]
    comptime C = Rank[Coordinates, M]
    comptime O = Rank[ReverseRotate, M]
    var expected = O.monad(source)
    same(L.monad(source), expected)
    same(C.monad(source), expected)
    var resolved = max(0, source.rank + M) if M < 0 else min(M, source.rank)
    same(expected, rank_monad[ReverseRotate](source, resolved))


def boundaries() raises:
    var dims = List[Int](length=65, fill=1)
    # Empty domain must be recognized before forming any overflowing stride.
    dims[0] = Int.MAX
    dims[1] = 2
    dims[64] = 0
    compare(Noun(List[Bool]()).with_shape(dims), 65)
    dims[0] = 0
    dims[64] = Int.MAX
    compare(Noun(List[Float64]()).with_shape(dims), 65)
    compare(fixture(NounDType.INT, List[Int](length=65, fill=1)), 65)

    for source in [fixture(NounDType.FLOAT64, [2, 1, 3, 2, 2]),
                   fixture(NounDType.BOOL, [0, 2, 3]),
                   fixture(NounDType.INT, [2, 0, 3]),
                   fixture(NounDType.FLOAT64, [2, 3, 0]), Noun(True)]:
        static_rank[0](source)
        static_rank[1](source)
        static_rank[2](source)
        static_rank[-1](source)
        static_rank[-2](source)
        static_rank[-6](source)
        static_rank[Int.MAX](source)

    # Nonconstant rank-five input: exercise every axis and atom rank.
    var high_rank = fixture(NounDType.INT, [2, 3, 1, 4, 2])
    for cell_rank in range(6):
        compare(high_rank, cell_rank)


def timed[Op: Verb](source: Noun) raises -> Int:
    var start = perf_counter_ns()
    var sink = 0
    for i in range(7):
        var output = Op.monad(source)
        sink += output.at(i).as_int()
    var elapsed = Int(perf_counter_ns() - start)
    assert_true(sink > 0)
    return elapsed // 7


def main() raises:
    anchors()
    var sources = 0
    var cases = 0
    shapes(List[Int](), sources, cases)
    assert_equal(sources, 1023)
    assert_equal(cases, 4779)
    boundaries()
    print("passed 6 hand-computed anchors")
    print("shape/dtype sweep:", sources, "sources,", cases, "ranked comparisons plus involutions")
    print("passed 3 high-rank boundaries, 35 static-rank cases, 6 rank-five axis cases")
    var volume = Iota.monad(Noun(List[Int]([32, 32, 32])))
    compare(volume, 3)
    print("ns/call: list coordinate native; 7 calls per batch on 32x32x32 Int64")
    for batch in range(3):
        var l: Int
        var c: Int
        var n: Int
        if batch == 0:
            l = timed[Lists](volume)
            c = timed[Coordinates](volume)
            n = timed[ReverseRotate](volume)
        elif batch == 1:
            c = timed[Coordinates](volume)
            n = timed[ReverseRotate](volume)
            l = timed[Lists](volume)
        else:
            n = timed[ReverseRotate](volume)
            l = timed[Lists](volume)
            c = timed[Coordinates](volume)
        print(l, c, n)
