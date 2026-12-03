"""Typed trapezoids: validation, ownership, spacing, panel and axis order."""

from std.math import inf, isnan, nan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

import mojj as jj
from fixtures import reference_cases
from dx_fixtures import reference_dx_cases
from coordinate_fixtures import reference_coordinate_cases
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


def _coordinates[scipy: Bool](y: jj.Noun, x: jj.Noun, axis: Int = -1) raises -> jj.Noun:
    comptime if scipy:
        return jj.scipy_integrate_trapezoid(y, axis, x=x)
    else:
        return jj.numpy_trapezoid(y, axis, x=x)


def coordinate_contract[scipy: Bool]() raises:
    var samples = jj.Noun(List[Float64]([1., 3., -2., 4.]))
    var x = jj.Noun(List[Float64]([0., 2., 2., -1.]))
    # Repeated and nonmonotonic coordinates preserve their supplied order.
    assert_equal(_coordinates[scipy](samples, x).as_float(), 1.)
    var decreasing = jj.Noun(List[Float64]([4., 3., 2., 1.]))
    assert_equal(_coordinates[scipy](samples, decreasing).as_float(), -3.5)
    var matrix = jj.Noun(List[Float64]([1., 3., -2., 4., 1., 3., -2., 4.])).with_shape([2, 4])
    var result = _coordinates[scipy](matrix, x)
    assert_equal(result.dims(), [2])
    assert_equal(result.float_values, [1., 1.])
    assert_equal(x.float_values, [0., 2., 2., -1.])
    x.float_values[0] = 10.
    assert_equal(_coordinates[scipy](matrix, x).float_values, [-19., -19.])
    assert_equal(result.float_values, [1., 1.])
    result.float_values[0] = 99.
    assert_equal(matrix.float_values[0], 1.)
    assert_equal(x.float_values[0], 10.)
    # Temporary coordinates and aliased y/x remain valid throughout evaluation;
    # returned storage is independent of either input's lifetime.
    assert_equal(_coordinates[scipy](samples, jj.Noun(List[Float64]([0., 2., 2., -1.]))).as_float(), 1.)
    assert_equal(_coordinates[scipy](samples, samples).as_float(), 7.5)

    var infinity = inf[DType.float64]()
    for value in [nan[DType.float64](), infinity, -infinity, -0.]:
        var singleton = jj.Noun(List[Float64]([value]))
        _same_value(_coordinates[scipy](singleton, singleton).as_float(), 0.)
        var single_axis = jj.Noun(List[Float64]([value, value])).with_shape([2, 1])
        for zero in _coordinates[scipy](single_axis, singleton).float_values:
            _same_value(zero, 0.)
    var empty = jj.Noun(List[Float64]()).with_shape([2, 0, 3])
    var zero_lanes = _coordinates[scipy](empty, jj.Noun(List[Float64]()), 1)
    assert_equal(zero_lanes.dims(), [2, 3])
    for value in zero_lanes.float_values:
        _same_value(value, 0.)
    assert_equal(_coordinates[scipy](empty, jj.Noun(List[Float64]([0., infinity])), 0).dims(), [0, 3])

    # No upstream length-one panel broadcasting, even for empty frames.
    for invalid_x in [jj.Noun(List[Float64]()), jj.Noun(List[Float64]([0.])), jj.Noun(List[Float64]([0., 1.])), jj.Noun(List[Float64]([0., 1., 2., 3., 4.]))]:
        with assert_raises(contains="one coordinate per sample"):
            _ = _coordinates[scipy](samples, invalid_x)
    with assert_raises(contains="one coordinate per sample"):
        _ = _coordinates[scipy](jj.Noun(List[Float64]()), jj.Noun(List[Float64]([0.])))
    with assert_raises(contains="one coordinate per sample"):
        _ = _coordinates[scipy](empty, jj.Noun(List[Float64]([0.])), 2)
    for invalid_x in [jj.Noun(1.), samples.with_shape([1, 4]), samples.with_shape([2, 2])]:
        with assert_raises(contains="one-dimensional"):
            _ = _coordinates[scipy](samples, invalid_x)
    for invalid_x in [jj.Noun(1), jj.Noun(True), jj.Noun(List[Int]([0, 1, 2, 3])), jj.Noun(List[Bool]([False, True, False, True]))]:
        with assert_raises(contains="Float64"):
            _ = _coordinates[scipy](samples, invalid_x)
    for axis in [Int.MIN, -2, 1, Int.MAX]:
        with assert_raises(contains="axis out of range"):
            _ = _coordinates[scipy](samples, x, axis)
    with assert_raises(contains="axis out of range"):
        _ = _coordinates[scipy](jj.Noun(1.), jj.Noun(List[Float64]([0.])))
    var malformed = samples.copy()
    malformed._dimensions.append(4)
    with assert_raises(contains="malformed"):
        _ = _coordinates[scipy](samples, malformed)
    malformed = samples.copy()
    malformed.int_values.append(1)
    with assert_raises(contains="malformed"):
        _ = _coordinates[scipy](samples, malformed)
    malformed = samples.copy()
    malformed.rank = -1
    with assert_raises(contains="malformed"):
        _ = _coordinates[scipy](samples, malformed)
    malformed = samples.with_shape([2, 2])
    malformed._dimensions[0] = 1
    with assert_raises(contains="malformed"):
        _ = _coordinates[scipy](samples, malformed)
    for invalid_y in [jj.Noun(1), jj.Noun(True), malformed.copy(), jj.Noun(List[Int]([1, 2, 3, 4]))]:
        with assert_raises():
            _ = _coordinates[scipy](invalid_y, x)
    var too_many = jj.Noun(List[Float64]([1.])).with_shape(List[Int](length=65, fill=1))
    with assert_raises(contains="at most 64"):
        _ = _coordinates[scipy](too_many, jj.Noun(List[Float64]([0.])))
    with assert_raises(contains="at most 64"):
        _ = _coordinates[scipy](samples, too_many)
    var overflow = jj.Noun(List[Float64]()).with_shape([0, Int.MAX // 8 + 1])
    with assert_raises(contains="shape byte count overflows"):
        _ = _coordinates[scipy](overflow, jj.Noun(List[Float64]()), 0)


def main() raises:
    contract[jj.numpy_trapezoid]()
    contract[jj.scipy_integrate_trapezoid]()
    dx_contract()
    unit_spacing_regression()
    coordinate_contract[False]()
    coordinate_contract[True]()
    var samples = jj.Noun(List[Float64]([1., 3., -2., 4.]))
    var x = jj.Noun(List[Float64]([0., 2., 2., -1.]))
    _same_value(jj.numpy_trapezoid(samples, x=x).as_float(), 1.)
    _same_value(jj.scipy_integrate_trapezoid(samples, axis=-1, x=x).as_float(), 1.)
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
    reference_coordinate_cases()
    print("typed trapezoid axis replay passed")
