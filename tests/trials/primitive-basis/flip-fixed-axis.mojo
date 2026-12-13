"""Replay fixed-axis phrases on dense nouns and compare modifier behavior.

Run: pixi run mojo run -I src tests/trials/primitive-basis/flip-fixed-axis.mojo
"""
from std.math import inf
from std.memory import bitcast
from std.testing import assert_equal, assert_true

from mojj import Expr, Noun
from mojj.nouns import shape_size


def assert_same(actual: Noun, expected: Noun) raises:
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.length(), expected.length())
    if expected.is_int():
        assert_equal(actual.int_values, expected.int_values)
    elif expected.is_bool():
        assert_equal(actual.bool_values, expected.bool_values)
    else:
        for i in range(expected.length()):
            assert_equal(bitcast[DType.uint64](actual.float_values[i]),
                         bitcast[DType.uint64](expected.float_values[i]))


def monad_error[phrase: StringLiteral](source: Noun) -> String:
    try:
        _ = Expr[phrase].monad(source)
    except e:
        return String(e)
    return ""


def dyad_error[phrase: StringLiteral](source: Noun) -> String:
    try:
        _ = Expr[phrase].dyad(Noun(2), source)
    except e:
        return String(e)
    return ""


def check[recipe: StringLiteral, target: StringLiteral](source: Noun, minimum_rank: Int) raises:
    if source.rank < minimum_rank:
        assert_equal(monad_error[recipe](source), "numpy axis out of range")
        assert_equal(monad_error[target](source), "numpy axis out of range")
    else:
        assert_same(Expr[recipe].monad(source), Expr[target].monad(source))


def check_both(source: Noun) raises:
    check["numpy.flip axis 0", "numpy.flipud"](source, 1)
    check["numpy.flip axis 1", "numpy.fliplr"](source, 2)


def sweep(dims: List[Int], special: List[Float64]) raises:
    var ints = List[Int]()
    var bools = List[Bool]()
    var floats = List[Float64]()
    for i in range(shape_size(dims)):
        ints.append(-i if i % 2 else Int.MAX - i)
        bools.append(i % 3 == 0)
        floats.append(special[i] if i < len(special) else Float64(i))
    check_both(Noun(ints).with_shape(dims))
    check_both(Noun(bools).with_shape(dims))
    check_both(Noun(floats).with_shape(dims))


def main() raises:
    var special = List[Float64]([
        -0.0, 0.0, inf[DType.float64](), -inf[DType.float64](),
        bitcast[DType.float64](UInt64(0x7ff8000000001234)),
        bitcast[DType.float64](UInt64(0x7ff0000000005678)),
    ])
    check_both(Noun(True))
    check_both(Noun(5))
    check_both(Noun(-0.0))
    for a in range(4):
        sweep([a], special)
        for b in range(4):
            sweep([a, b], special)
            for c in range(4):
                sweep([a, b, c], special)
                for d in range(4):
                    sweep([a, b, c, d], special)

    var source = Noun(List[Int]([0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11])).with_shape([2, 2, 3])
    assert_same(Expr["numpy.flip axis 0 rank 2"].monad(source), Expr["numpy.flipud rank 2"].monad(source))
    assert_same(Expr["numpy.flip axis 1 rank 2"].monad(source), Expr["numpy.fliplr rank 2"].monad(source))
    assert_equal(monad_error["numpy.flip axis 1 rank 1"](source), "numpy axis out of range")
    assert_equal(monad_error["numpy.fliplr rank 1"](source), "numpy axis out of range")
    assert_equal(dyad_error["numpy.flipud"](source), "numpy_flipud requires one argument")
    assert_equal(dyad_error["numpy.flip axis 0"](source), "numpy_flip axis 0 requires one argument")
    assert_equal(dyad_error["numpy.fliplr"](source), "numpy_fliplr requires one argument")
    assert_equal(dyad_error["numpy.flip axis 1"](source), "numpy_flip axis 1 requires one argument")

    assert_equal(Expr["numpy.flipud rank 2"].describe(), 'numpy.flipud " 2')
    assert_equal(Expr["numpy.flip axis 0 rank 2"].describe(), 'numpy.flip axis 0 " 2')
    assert_equal(Expr["numpy.fliplr rank 2"].describe(), 'numpy.fliplr " 2')
    assert_equal(Expr["numpy.flip axis 1 rank 2"].describe(), 'numpy.flip axis 1 " 2')
    print("Fixed-axis flip: 2046 direct comparisons, rank and dyad controls, descriptions preserved")
