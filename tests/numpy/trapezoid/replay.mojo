"""Typed unit-spacing trapezoids: validation, empty lanes, ownership and axis order."""

from std.math import inf, isnan, nan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

import mojj as jj
from fixtures import reference_cases
from mojj import Expr


def _same(x: jj.Noun, y: jj.Noun) raises:
    assert_equal(x.dims(), y.dims())
    assert_true(x.dtype == y.dtype)
    if x.is_scalar():
        assert_equal(
            bitcast[DType.uint64](x.float_value), bitcast[DType.uint64](y.float_value)
        )
        return
    assert_equal(len(x.float_values), len(y.float_values))
    for i in range(len(x.float_values)):
        assert_equal(
            bitcast[DType.uint64](x.float_values[i]), bitcast[DType.uint64](y.float_values[i])
        )


def contract[kernel: def(jj.Noun, Int) raises thin -> jj.Noun]() raises:
    var samples = jj.Noun(List[Float64]([1., 3., -2., 4.]))
    assert_equal(kernel(samples, 0).as_float(), 3.5)
    var matrix = samples.with_shape([2, 2])
    var rows = kernel(matrix, -1)
    assert_equal(rows.dims(), [2])
    assert_equal(rows.float_values, [2., 1.])
    assert_equal(kernel(matrix, -2).float_values, [-0.5, 3.5])
    rows.float_values[0] = 99.
    assert_equal(matrix.float_values, samples.float_values)
    matrix.float_values[0] = 88.
    assert_equal(rows.float_values, [99., 1.])

    var empty = jj.Noun(List[Float64]()).with_shape([2, 0, 3])
    var zero_lanes = kernel(empty, 1)
    assert_equal(zero_lanes.dims(), [2, 3])
    assert_equal(zero_lanes.float_values, [0., 0., 0., 0., 0., 0.])
    assert_equal(kernel(empty, 0).dims(), [0, 3])
    assert_equal(kernel(empty, 2).dims(), [2, 0])
    assert_equal(kernel(jj.Noun(List[Float64]()), -1).as_float(), 0.)
    var zeros = jj.Noun(List[Float64]([-0., -0., -0., -0.])).with_shape([2, 2])
    for axis in [0, 1]:
        for value in kernel(zeros, axis).float_values:
            assert_equal(bitcast[DType.uint64](value), UInt64(0))
    for sample in [nan[DType.float64](), inf[DType.float64](), -0.]:
        assert_equal(bitcast[DType.uint64](kernel(jj.Noun(List[Float64]([sample])), 0).as_float()), UInt64(0))
    var huge = bitcast[DType.float64](UInt64(0x7fefffffffffffff))
    assert_equal(kernel(jj.Noun(List[Float64]([huge, huge])), 0).as_float(), inf[DType.float64]())
    assert_equal(kernel(jj.Noun(List[Float64]([huge, -huge, -huge, huge])), 0).as_float(), -inf[DType.float64]())
    assert_true(isnan(kernel(jj.Noun(List[Float64]([inf[DType.float64](), -inf[DType.float64]()])), 0).as_float()))
    assert_true(isnan(kernel(jj.Noun(List[Float64]([1., nan[DType.float64]()])), 0).as_float()))
    var tiny = bitcast[DType.float64](UInt64(1))
    assert_equal(bitcast[DType.uint64](kernel(jj.Noun(List[Float64]([tiny, tiny])), 0).as_float()), UInt64(1))

    for axis in [Int.MIN, -2, 1, Int.MAX]:
        with assert_raises(contains="axis out of range"):
            _ = kernel(samples, axis)
    for axis in [-1, 0]:
        with assert_raises(contains="axis out of range"):
            _ = kernel(jj.Noun(1.), axis)
    for invalid in [jj.Noun(True), jj.Noun(1), jj.Noun(List[Int]([1, 2]))]:
        with assert_raises(contains="Float64"):
            _ = kernel(invalid, 0)
    var malformed = samples.with_shape([2, 2])
    malformed._dimensions[0] = 1
    with assert_raises(contains="malformed"):
        _ = kernel(malformed, -1)
    malformed = samples.copy()
    malformed.rank = -1
    with assert_raises(contains="malformed"):
        _ = kernel(malformed, -1)
    malformed = samples.copy()
    malformed._dimensions.append(4)
    with assert_raises(contains="malformed"):
        _ = kernel(malformed, -1)
    malformed = samples.copy()
    malformed.int_values.append(1)
    with assert_raises(contains="malformed"):
        _ = kernel(malformed, -1)
    malformed = jj.Noun(1.)
    malformed.float_values.append(1.)
    with assert_raises(contains="malformed"):
        _ = kernel(malformed, -1)

    # Reshape the two samples onto an interior axis at maximum supported rank.
    var dims = List[Int](length=64, fill=1)
    dims[31] = 2
    var two = jj.Noun(List[Float64]([1., 3.])).with_shape(dims)
    assert_equal(kernel(two, -33).dims(), List[Int](length=63, fill=1))
    assert_equal(kernel(two, 31).float_values, [2.])
    var too_high = jj.Noun(List[Float64]([1.])).with_shape(List[Int](length=65, fill=1))
    with assert_raises(contains="64 dimensions"):
        _ = kernel(too_high, -1)
    var too_large = jj.Noun(List[Float64]()).with_shape([0, Int.MAX // 8 + 1])
    with assert_raises(contains="byte count"):
        _ = kernel(too_large, 1)
    var empty_frame = jj.Noun(List[Float64]()).with_shape([0, 1 << 30, 1 << 22])
    assert_equal(kernel(empty_frame, -1).dims(), [0, 1 << 30])
    assert_equal(kernel(empty_frame, 1).dims(), [0, 1 << 22])


def main() raises:
    contract[jj.numpy_trapezoid]()
    contract[jj.scipy_integrate_trapezoid]()
    var matrix = jj.Noun(List[Float64]([1., 3., -2., 4.])).with_shape([2, 2])
    assert_equal(jj.numpy_trapezoid(matrix).float_values, [2., 1.])
    assert_equal(jj.scipy_integrate_trapezoid(matrix).float_values, [2., 1.])
    assert_equal(jj.numpy_trapezoid(matrix, axis=-2).float_values, [-0.5, 3.5])
    assert_equal(jj.scipy_integrate_trapezoid(matrix, axis=-2).float_values, [-0.5, 3.5])
    _same(Expr["numpy_trapezoid"].monad(matrix), jj.numpy_trapezoid(matrix))
    _same(Expr["scipy_integrate_trapezoid"].monad(matrix), jj.scipy_integrate_trapezoid(matrix))
    _same(Expr["numpy_trapezoid axis 0"].monad(matrix), jj.numpy_trapezoid(matrix, axis=0))
    _same(Expr["scipy_integrate_trapezoid axis _2"].monad(matrix), jj.scipy_integrate_trapezoid(matrix, axis=-2))
    assert_equal(Expr["numpy_trapezoid"].describe(), "numpy_trapezoid")
    assert_equal(Expr["scipy_integrate_trapezoid axis _1"].describe(), "scipy_integrate_trapezoid axis _1")
    var from_phrase = Expr["numpy_trapezoid"].monad(matrix)
    from_phrase.float_values[0] = 99.
    assert_equal(matrix.float_values, jj.Noun(List[Float64]([1., 3., -2., 4.])).with_shape([2, 2]).float_values)
    with assert_raises(contains="requires one argument"):
        _ = Expr["numpy_trapezoid"].dyad(matrix, matrix)
    with assert_raises(contains="requires one argument"):
        _ = Expr["scipy_integrate_trapezoid"].dyad(matrix, matrix)
    reference_cases()
    print("typed trapezoid axis replay passed")
