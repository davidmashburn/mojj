"""Exercise the exact expanded packedTranspose verb. The ledger checks its spelling."""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_true

from mojj import Expr, Noun
from mojj.arrays import Transpose
from mojj.nouns import shape_size
from transpose_basis_cells import assert_same, fails_monad, numpy_rejects


comptime PACKED = "(reverse of shape) reshape ((ravel of numpy.transpose) of (((((((minus of (plus insert)) take numpy.argsort) of ((1 bind less) times ((times insert) of (0 bind less)))) gather right) append ((times insert) of (0 bind less))) of shape) reshape ravel))"


def check(dims: List[Int]) raises:
    var ints = List[Int]()
    var bools = List[Bool]()
    var floats = List[Float64]()
    for i in range(shape_size(dims)):
        ints.append(i)
        bools.append(i % 3 == 1)
        if i == 0:
            floats.append(-0.0)
        elif i == 1:
            floats.append(bitcast[DType.float64](UInt64(0x7ff0000000001234)))
        elif i == 2:
            floats.append(bitcast[DType.float64](UInt64(0xfff800000000abcd)))
        else:
            floats.append(Float64(i))
    for source in [Noun(ints^).with_shape(dims), Noun(bools^).with_shape(dims),
                   Noun(floats^).with_shape(dims)]:
        assert_same(Expr[PACKED].monad(source), Transpose.monad(source))


def main() raises:
    var shapes = 0
    var combinations = 1
    for rank in range(5):
        for index in range(combinations):
            var dims = List[Int]()
            var remaining = index
            for _ in range(rank):
                dims.append(remaining % 4)
                remaining //= 4
            check(dims)
            shapes += 1
        combinations *= 4
    assert_equal(shapes, 341)
    for rank in [64, 65, 128, 4096]:
        var dims = List[Int](length=rank, fill=1)
        check(dims)
        dims[0] = 2
        dims[rank // 2] = 3
        dims[rank - 1] = 4
        check(dims)
        dims[0] = Int.MAX
        dims[rank - 1] = Int.MAX
        dims[rank // 2] = 0
        check(dims)
    check([0, Int.MAX, 2])
    check([Int.MAX, 2, 0])
    assert_true(numpy_rejects(Noun(List[Bool]()).with_shape([0, Int.MAX, 2])))
    assert_true(numpy_rejects(Noun(1).with_shape(List[Int](length=65, fill=1))))
    print("Packed transpose:", (shapes + 14) * 3, "exact calls across three dtypes")

    for source in [Expr["2 3 4 reshape iota 24"].value(),
                   Noun(List[Int]()).with_shape([0, 3, 4])]:
        assert_same(Expr["(" + PACKED + ") rank 2"].monad(source),
                    Expr["transpose rank 2"].monad(source))
        assert_same(Expr["shape atop (" + PACKED + ")"].monad(source),
                    Expr["shape atop transpose"].monad(source))
    assert_true(Expr[PACKED].describe() != Expr["transpose"].describe())
    var malformed = Noun(True)
    malformed.float_values.append(17.0)
    assert_true(fails_monad[Transpose](malformed))
    assert_same(Expr[PACKED].monad(malformed), Noun(True))
    print("Rank and Atop agree. Description and malformed-storage admission differ.")
