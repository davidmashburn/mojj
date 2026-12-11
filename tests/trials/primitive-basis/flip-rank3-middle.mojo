"""Check the parsed rank-3 middle flip against both signed typed axes.

Run: pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/flip-rank3-middle.mojo
"""
from std.collections import List
from std.math import inf
from std.memory import bitcast
from std.testing import assert_equal, assert_true

from mojj import Expr, Noun, numpy_flip
from mojj.nouns import shape_size


def _assert_same(actual: Noun, expected: Noun) raises:
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.length(), expected.length())
    if expected.is_int():
        assert_equal(actual.int_values, expected.int_values)
    elif expected.is_bool():
        assert_equal(actual.bool_values, expected.bool_values)
    else:
        for i in range(expected.length()):
            assert_equal(
                bitcast[DType.uint64](actual.float_values[i]),
                bitcast[DType.uint64](expected.float_values[i]),
            )


def _check(source: Noun) raises -> Int:
    # Evaluate the phrase itself, rather than reimplementing it in host arithmetic.
    var actual = Expr["reverse rank 2"].monad(source)
    assert_true(actual.dtype == source.dtype)
    assert_equal(actual.dims(), source.dims())
    for axis in [1, -2]:
        _assert_same(actual, numpy_flip(source, axis))
    return 2


def main() raises:
    var checks = 0
    # These initial atoms also test raw Float64 bit preservation, including NaNs.
    var special = List[Float64]([
        -0.0, 0.0, -1.5, 2.25, inf[DType.float64](), -inf[DType.float64](),
        bitcast[DType.float64](UInt64(0x7ff8000000005678)),
        bitcast[DType.float64](UInt64(0x7ff0000000001234)),
    ])
    # Includes asymmetric 2x3x4 cells, every singleton position, every zero-axis
    # position and their combinations, for Bool, Int64, and Float64.
    for height in range(5):
        for width in range(5):
            for depth in range(5):
                var dims = List[Int]([height, width, depth])
                var ints = List[Int]()
                var floats = List[Float64]()
                var bools = List[Bool]()
                for i in range(shape_size(dims)):
                    ints.append(i - 11)
                    floats.append(special[i] if i < len(special) else Float64(i) + 0.5)
                    bools.append((i % 5 == 0) or (i % 7 == 2))
                checks += _check(Noun(ints).with_shape(dims))
                checks += _check(Noun(floats).with_shape(dims))
                checks += _check(Noun(bools).with_shape(dims))
    assert_equal(checks, 750)
    print("Verified reverse rank 2: 125 rank-3 shapes x 3 dtypes x axes 1/-2 =", checks)
