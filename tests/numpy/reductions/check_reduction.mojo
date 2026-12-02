from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_raises

import mojj as jj
from mojj.nouns import shape_size
from _checks import check, noun


def repeated(pattern: List[UInt64], dims: List[Int]) raises -> jj.Noun:
    var count = shape_size(dims)
    var data = List[Float64](capacity=count)
    for i in range(count):
        data.append(bitcast[DType.float64](pattern[i % len(pattern)]))
    var y = jj.Noun.from_owned_float64(data^)
    y.set_shape(dims)
    return y^


def outputs[phrase: StringLiteral](
    y: jj.Noun, typed: jj.Noun, kept: jj.Noun, bits: List[UInt64],
    dims: List[Int], kept_dims: List[Int],
) raises:
    var bounds = List[Float64](length=len(bits), fill=0)
    var expected = noun(bits, dims)
    check(String(phrase), typed, expected, bounds)
    check(String(phrase), jj.Expr[phrase].monad(y), expected, bounds)
    check(String(phrase) + " keepdims", kept, noun(bits, kept_dims), bounds)
    assert_equal(jj.Expr[phrase].describe(), String(phrase))


def sum_overloads[
    whole: def(jj.Noun) raises thin -> jj.Noun,
    along: def(jj.Noun, Int) raises thin -> jj.Noun,
](y: jj.Noun) raises:
    assert_equal(whole(y).as_float(), 10.)
    assert_equal(along(y, 0).as_floats(), List[Float64]([4., 6.]))


def contract() raises:
    var y = repeated([0x4000000000000000, 0x4008000000000000], [2, 2])
    sum_overloads[jj.numpy_sum, jj.numpy_sum](y)
    assert_equal(jj.Expr["numpy_mean of numpy_prod axis _1"].monad(y).as_float(), 6.)
    assert_equal(y.as_floats(), List[Float64]([2., 3., 2., 3.]))
    with assert_raises(contains="requires one argument"):
        _ = jj.Expr["numpy_prod"].dyad(y, y)
    with assert_raises(contains="requires one argument"):
        _ = jj.Expr["numpy_mean"].dyad(y, y)
    with assert_raises(contains="require Float64"):
        _ = jj.numpy_mean(jj.Noun(True))
    with assert_raises(contains="require Float64"):
        _ = jj.numpy_prod(jj.Noun(1))
    var empty = jj.Noun(List[Float64]()).with_shape([Int.MAX, 0])
    with assert_raises(contains="storage byte count overflows Int"):
        _ = jj.numpy_mean(empty, 1, keepdims=True)
    with assert_raises(contains="storage byte count overflows Int"):
        _ = jj.numpy_prod(empty, 1)
    var malformed = y.copy()
    malformed.rank = 3
    with assert_raises(contains="malformed"):
        _ = jj.numpy_prod(malformed)
    with assert_raises(contains="malformed"):
        _ = jj.numpy_mean(malformed)
