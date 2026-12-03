"""Typed uniform-spacing trapezoids: validation, ownership, panel and axis order."""

from std.math import inf, isnan, nan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

import mojj as jj
from fixtures import reference_cases
from dx_fixtures import reference_dx_cases
from mojj import Expr


def _same_value(actual: Float64, expected: Float64) raises:
    if isnan(expected):
        assert_true(isnan(actual))
    else:
        assert_equal(bitcast[DType.uint64](actual), bitcast[DType.uint64](expected))


def _same(x: jj.Noun, y: jj.Noun) raises:
    assert_equal(x.dims(), y.dims())
    assert_true(x.dtype == y.dtype)
    if x.is_scalar():
        _same_value(x.float_value, y.float_value)
        return
    assert_equal(len(x.float_values), len(y.float_values))
    for i in range(len(x.float_values)):
        _same_value(x.float_values[i], y.float_values[i])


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


def _both_dx(y: jj.Noun, axis: Int, dx: Float64) raises -> jj.Noun:
    var actual = jj.numpy_trapezoid(y, axis, dx=dx)
    _same(actual, jj.scipy_integrate_trapezoid(y, axis, dx=dx))
    return actual^


def dx_contract() raises:
    var samples = jj.Noun(List[Float64]([1., 3., -2., 4.]))
    assert_equal(_both_dx(samples, 0, 2.5).as_float(), 8.75)
    assert_equal(_both_dx(samples, -1, -2.).as_float(), -7.)
    var matrix = samples.with_shape([2, 2])
    var rows = _both_dx(matrix, -1, -2.)
    assert_equal(rows.dims(), [2])
    assert_equal(rows.float_values, [-4., -2.])
    assert_equal(_both_dx(matrix, -2, 2.5).float_values, [-1.25, 8.75])
    rows.float_values[0] = 99.
    assert_equal(matrix.float_values, [1., 3., -2., 4.])
    matrix.float_values[0] = 88.
    assert_equal(rows.float_values, [99., -2.])

    var infinity = inf[DType.float64]()
    var huge = bitcast[DType.float64](UInt64(0x7fefffffffffffff))
    var tiny = bitcast[DType.float64](UInt64(1))
    # Multiplication occurs before halving, not after summing unit panels.
    assert_equal(_both_dx(jj.Noun(List[Float64]([1., 1.])), 0, huge).as_float(), infinity)
    assert_equal(bitcast[DType.uint64](_both_dx(jj.Noun(List[Float64]([1., 1.])), 0, tiny).as_float()), UInt64(1))
    assert_true(isnan(_both_dx(jj.Noun(List[Float64]([huge, huge])), 0, 0.).as_float()))
    assert_true(isnan(_both_dx(jj.Noun(List[Float64]([0., 0.])), 0, infinity).as_float()))
    for dx in [0., -0., -2., tiny, infinity, -infinity, nan[DType.float64]()]:
        for y in [jj.Noun(List[Float64]()), jj.Noun(List[Float64]([infinity])), jj.Noun(List[Float64]([nan[DType.float64]()]))]:
            assert_equal(bitcast[DType.uint64](_both_dx(y, 0, dx).as_float()), UInt64(0))
        var empty = jj.Noun(List[Float64]()).with_shape([2, 0, 3])
        var zeros = _both_dx(empty, 1, dx)
        assert_equal(zeros.dims(), [2, 3])
        for value in zeros.float_values:
            assert_equal(bitcast[DType.uint64](value), UInt64(0))
        assert_equal(_both_dx(empty, -1, dx).dims(), [2, 0])
    for dx in [0., -0.]:
        assert_equal(bitcast[DType.uint64](_both_dx(samples, 0, dx).as_float()), UInt64(0))

    # Nonfinite/zero dx never bypasses validation or permits malformed storage.
    var malformed = samples.with_shape([2, 2])
    malformed._dimensions[0] = 1
    for dx in [0., infinity, nan[DType.float64]()]:
        for invalid in [jj.Noun(1.), jj.Noun(List[Int]([1, 2])), malformed.copy()]:
            with assert_raises():
                _ = jj.numpy_trapezoid(invalid, dx=dx)
            with assert_raises():
                _ = jj.scipy_integrate_trapezoid(invalid, dx=dx)
        for axis in [Int.MIN, -2, 1, Int.MAX]:
            with assert_raises(contains="axis out of range"):
                _ = _both_dx(samples, axis, dx)


def unit_spacing_regression() raises:
    var tiny = bitcast[DType.float64](UInt64(1))
    var huge = bitcast[DType.float64](UInt64(0x7fefffffffffffff))
    for values in [List[Float64]([1., 3., -2., 4.]), List[Float64]([-0., -0., tiny, tiny]), List[Float64]([huge, huge, -huge, -huge])]:
        var y = jj.Noun(values.copy()).with_shape([2, 2])
        _same(jj.numpy_trapezoid(y), jj.numpy_trapezoid(y, dx=1.))
        _same(jj.scipy_integrate_trapezoid(y), jj.scipy_integrate_trapezoid(y, dx=1.))
        _same(Expr["numpy_trapezoid"].monad(y), jj.numpy_trapezoid(y, dx=1.))
        _same(Expr["scipy_integrate_trapezoid"].monad(y), jj.scipy_integrate_trapezoid(y, dx=1.))
        _same(Expr["numpy_trapezoid axis 0"].monad(y), jj.numpy_trapezoid(y, 0, dx=1.))
        _same(Expr["scipy_integrate_trapezoid axis _2"].monad(y), jj.scipy_integrate_trapezoid(y, -2, dx=1.))
    for count in [7, 8, 9, 127, 128, 129]:
        var values = List[Float64](length=count + 1, fill=1.)
        values[0] = 2e16
        values[count] = -2e16
        var y = jj.Noun.from_owned_float64(values^)
        _same(jj.numpy_trapezoid(y), jj.numpy_trapezoid(y, dx=1.))
        _same(jj.scipy_integrate_trapezoid(y), jj.scipy_integrate_trapezoid(y, dx=1.))
        _same(Expr["numpy_trapezoid"].monad(y), jj.numpy_trapezoid(y, dx=1.))
        _same(Expr["scipy_integrate_trapezoid"].monad(y), jj.scipy_integrate_trapezoid(y, dx=1.))


def main() raises:
    contract[jj.numpy_trapezoid]()
    contract[jj.scipy_integrate_trapezoid]()
    dx_contract()
    unit_spacing_regression()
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
    reference_dx_cases()
    print("typed trapezoid axis replay passed")
