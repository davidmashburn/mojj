"""Bounded runtime-axis probes. check.py supplies independent inputs/oracles."""
from std.collections import List
from std.math import isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

import mojj as jj
from mojj.nouns import NounDType


def noun(bits: List[UInt64], dims: List[Int]) raises -> jj.Noun:
    var values = List[Float64](capacity=len(bits))
    for value in bits:
        values.append(bitcast[DType.float64](value))
    return jj.Noun(values^).with_shape(dims)


def emit(name: String, path: String, y: jj.Noun) raises:
    assert_true(y.dtype == NounDType.FLOAT64)
    var bits = List[UInt64]()
    for i in range(y.length()):
        var value = y.float_value if y.is_scalar() else y.float_values[i]
        bits.append(bitcast[DType.uint64](value))
    print("RESULT|" + name + "|" + path + "|" + String(y.dims()) + "|" + String(bits))


def same(actual: jj.Noun, expected: jj.Noun) raises:
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.rank, expected.rank)
    assert_equal(actual.length(), expected.length())
    for i in range(actual.length()):
        var a = actual.float_value if actual.is_scalar() else actual.float_values[i]
        var b = expected.float_value if expected.is_scalar() else expected.float_values[i]
        if isnan(a) and isnan(b):
            continue
        assert_equal(bitcast[DType.uint64](a), bitcast[DType.uint64](b))


def calibrate(y: jj.Noun, recording_axis: Int) raises -> jj.Noun:
    var means = jj.numpy_mean(y, recording_axis, keepdims=True)
    return jj.numpy_subtract(y, means)


def probe[kept_mean: StringLiteral, center: StringLiteral, kept_shape: StringLiteral](
    name: String, y: jj.Noun, recording_axis: Int,
) raises:
    var before = y.copy()
    var axis = jj.Noun(recording_axis)
    var means = jj.numpy_mean(y, recording_axis, keepdims=True)
    var host = calibrate(y, recording_axis)
    same(host, jj.numpy_subtract(y, means))
    emit(name, "typed-mean", means)
    emit(name, "host-center", host)
    emit(name, "phrase-mean", jj.Expr[kept_mean].dyad(axis, y))
    emit(name, "phrase-center", jj.Expr[center].dyad(axis, y))
    try:
        emit(name, "unkept-center", jj.numpy_subtract(y, jj.numpy_mean(y, recording_axis)))
    except e:
        print("ERROR|" + name + "|unkept-center|" + String(e))
    if name == "cube-interior":
        var dims = jj.Expr[kept_shape].dyad(axis, y)
        var wrong = jj.Expr["reshape"].dyad(dims, jj.numpy_mean(y, recording_axis))
        print("SHAPE|no-ravel|" + String(wrong.dims()))
    same(y, before)
    assert_equal(axis.int_value, recording_axis)


def invalid[kept_mean: StringLiteral, center: StringLiteral](
    name: String, y: jj.Noun, recording_axis: Int,
) raises:
    with assert_raises(contains="axis out of range"):
        _ = calibrate(y, recording_axis)
    with assert_raises(contains="transpose axes must be distinct and in range"):
        _ = jj.Expr[kept_mean].dyad(jj.Noun(recording_axis), y)
    with assert_raises(contains="transpose axes must be distinct and in range"):
        _ = jj.Expr[center].dyad(jj.Noun(recording_axis), y)
    print("REJECT|" + name + "|" + String(recording_axis))
