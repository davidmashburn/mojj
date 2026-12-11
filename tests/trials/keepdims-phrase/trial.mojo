"""Native probes of shipped phrases; check.py supplies independent case data."""
from std.collections import List
from std.memory import bitcast
from std.math import isnan
from std.testing import assert_equal, assert_raises, assert_true

import mojj as jj
from mojj._syntax import parse
from mojj.nouns import NounDType


comptime ROW_SUM = "numpy.sum axis _1"
comptime ROW_KEPT = "stitch of numpy.sum axis _1"
comptime COLUMN_SUM = "numpy.sum axis 0"
comptime COLUMN_KEPT = "laminate of numpy.sum axis 0"
comptime ROW_MEAN = "stitch of (numpy.sum axis _1 divide (tail of shape))"
comptime CENTER = "right numpy_subtract (" + ROW_MEAN + ")"
comptime PREFIX = "minus (numpy.sum axis _1 divide (tail of shape))"
comptime CENTER_MEAN = "right numpy_subtract (stitch of numpy_mean axis _1)"
comptime INTERIOR_KEPT = "(0 1 0 plus (1 0 1 times shape)) reshape (ravel of numpy.sum axis 1)"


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


def same(name: String, actual: jj.Noun, expected: jj.Noun) raises:
    assert_true(actual.dtype == expected.dtype, name + ": dtype")
    assert_equal(actual.rank, expected.rank, name + ": rank")
    assert_equal(actual.dims(), expected.dims(), name + ": shape")
    assert_equal(actual.length(), expected.length(), name + ": length")
    for i in range(actual.length()):
        var a = actual.float_value if actual.is_scalar() else actual.float_values[i]
        var b = expected.float_value if expected.is_scalar() else expected.float_values[i]
        if isnan(a) and isnan(b):
            continue
        assert_equal(bitcast[DType.uint64](a), bitcast[DType.uint64](b), name + ": bits")


def matrix(name: String, y: jj.Noun) raises:
    assert_equal(y.rank, 2)
    var before = y.copy()
    var width = jj.Noun(Float64(y.dims()[1]))
    var typed_row = jj.numpy_sum(y, -1, keepdims=True)
    var typed_column = jj.numpy_sum(y, 0, keepdims=True)
    var means = jj.numpy_divide(typed_row, width)
    var centered = jj.numpy_subtract(y, means)
    same(name, jj.Expr[ROW_KEPT].monad(y), typed_row)
    same(name, jj.Expr["stitch of numpy.sum axis 1"].monad(y), typed_row)
    same(name, jj.Expr[COLUMN_KEPT].monad(y), typed_column)
    same(name, jj.Expr["laminate of numpy.sum axis _2"].monad(y), typed_column)
    same(name, jj.Expr[ROW_MEAN].monad(y), means)
    same(name, jj.Expr[CENTER].monad(y), centered)
    same(name, jj.Expr[PREFIX].monad(y), centered)
    same(name, jj.Expr[CENTER_MEAN].monad(y), centered)
    same(name, jj.numpy_mean(y, -1, keepdims=True), means)
    same(name, jj.Expr["right numpy_subtract (numpy.sum axis 0)"].monad(y),
         jj.numpy_subtract(y, typed_column))
    same(name, y, before)
    emit(name, "row-sum", typed_row)
    emit(name, "column-sum", typed_column)
    emit(name, "row-mean", means)
    emit(name, "typed-mean", jj.numpy_mean(y, -1, keepdims=True))
    emit(name, "center", centered)
    emit(name, "column-consumer", jj.numpy_subtract(y, typed_column))
    # Keep the tempting alternatives observable, including silent wrong shapes.
    try:
        emit(name, "numpy-unkept-row", jj.Expr["right numpy_subtract (numpy.sum axis _1 divide (tail of shape))"].monad(y))
    except e:
        print("ERROR|" + name + "|numpy-unkept-row|" + String(e))
    try:
        emit(name, "prefix-unkept-column", jj.Expr["minus (numpy.sum axis 0)"].monad(y))
    except e:
        print("ERROR|" + name + "|prefix-unkept-column|" + String(e))
    try:
        emit(name, "prefix-kept-row", jj.Expr["minus (stitch of numpy.sum axis _1)"].monad(y))
    except e:
        print("ERROR|" + name + "|prefix-kept-row|" + String(e))
    emit(name, "transpose-row-sum", jj.Expr["stitch of numpy.sum axis 0 of transpose"].monad(y))


def interior(name: String, y: jj.Noun) raises:
    var kept = jj.numpy_sum(y, 1, keepdims=True)
    same(name, jj.Expr[INTERIOR_KEPT].monad(y), kept)
    same(name, jj.Expr["right numpy_subtract (" + INTERIOR_KEPT + ")"].monad(y),
         jj.numpy_subtract(y, kept))
    emit(name, "interior-sum", kept)
    emit(name, "interior-consumer", jj.numpy_subtract(y, kept))
    emit(name, "interior-stitch", jj.Expr["stitch of numpy.sum axis 1"].monad(y))


def contracts() raises:
    var y = jj.Noun(List[Float64]([1., 2., 3., 4., 5., 6.])).with_shape([2, 3])
    with assert_raises(contains="axis out of range"):
        _ = jj.Expr["stitch of numpy.sum axis 2"].monad(y)
    with assert_raises(contains="axis out of range"):
        _ = jj.numpy_sum(y, 2, keepdims=True)
    # Matrix-specialized wrappers are explicitly not scalar/vector keepdims.
    var scalar = jj.Noun(4.)
    var vector = jj.Noun(List[Float64]([1., 2., 3.]))
    emit("scalar", "typed-sum", jj.numpy_sum(scalar, -1, keepdims=True))
    emit("scalar", "matrix-wrapper", jj.Expr[ROW_KEPT].monad(scalar))
    emit("vector", "typed-sum", jj.numpy_sum(vector, -1, keepdims=True))
    emit("vector", "matrix-wrapper", jj.Expr[ROW_KEPT].monad(vector))
    assert_true(parse("numpy.sum axis _1 keepdims True").error != "")
    print("DESCRIPTION|" + jj.Expr[ROW_KEPT].describe())
    print("DESCRIPTION|" + jj.Expr[INTERIOR_KEPT].describe())
