"""Trial-only 1D nonuniform Simpson caller: sampled power (W) -> energy (J)."""

from std.collections import List
from std.math import isfinite
from std.memory import bitcast
from std.sys import argv
from std.testing import assert_equal, assert_raises, assert_true

import mojj as jj
from mojj._noun_storage import _validate_float64
from mojj.scipy_simpson import _CompensatedSum


def finite(value: Float64) raises -> Float64:
    if not isfinite(value):
        raise Error("nonfinite quadrature intermediate or result")
    return value


def sixth(width: Float64) raises -> Float64:
    var scale = finite(width) / 6.0
    if scale == 0.0:
        raise Error("quadrature scale underflow")
    return scale


def nonuniform_simpson(y: jj.Noun, x: jj.Noun) raises -> jj.Noun:
    """Borrow two owned Float64 vectors; return an independent scalar noun.

    Strictly increasing OR decreasing, finite coordinates only, without sorting.
    Empty vectors, mismatched lengths and nonfinite ordinates are errors.
    One sample returns +0; two use a trapezoid. Three or more integrate adjacent
    quadratic interpolants; an even count adds the last-interval correction.
    Nonfinite intermediates, lost spacing ratios and zero quadrature scales
    raise. Remaining finite arithmetic, including underflow, rounds in Float64.
    """
    _validate_float64(y)
    _validate_float64(x)
    if not y.is_vector() or not x.is_vector():
        raise Error("nonuniform Simpson requires two one-dimensional vectors")
    var n = y.length()
    if n != x.length():
        raise Error("nonuniform Simpson needs one coordinate per sample")
    if n == 0:
        raise Error("nonuniform Simpson needs at least one sample")
    for i in range(n):
        if not isfinite(x.float_values[i]) or not isfinite(y.float_values[i]):
            raise Error("nonuniform Simpson requires finite coordinates and samples")
    if n == 1:
        return jj.Noun(0.0)

    var increasing = x.float_values[1] > x.float_values[0]
    for i in range(n - 1):
        var step = finite(x.float_values[i + 1] - x.float_values[i])
        if step == 0.0 or (step > 0.0) != increasing:
            raise Error("coordinates must be strictly monotone without repeats")

    var area = _CompensatedSum(0.0, 0.0)
    if n == 2:
        var half = 0.5 * (x.float_values[1] - x.float_values[0])
        if half == 0.0:
            raise Error("quadrature scale underflow")
        area.add(finite(half * y.float_values[0]))
        area.add(finite(half * y.float_values[1]))
    else:
        # Dimensionless ratios avoid forming h0*h1 and powers of the spacing.
        # The three weights integrate the interpolant over [x[i], x[i+2]].
        for i in range(0, n - 2, 2):
            var h0 = x.float_values[i + 1] - x.float_values[i]
            var h1 = x.float_values[i + 2] - x.float_values[i + 1]
            var r01 = finite(h0 / h1)
            var r10 = finite(h1 / h0)
            if r01 == 0.0 or r10 == 0.0:
                raise Error("spacing ratio underflow")
            var scale = sixth(h0 + h1)
            var w0 = finite(scale * (2.0 - r10))
            var w1 = finite(finite(scale * (1.0 + r10)) * (1.0 + r01))
            var w2 = finite(scale * (2.0 - r01))
            area.add(finite(w0 * y.float_values[i]))
            area.add(finite(w1 * y.float_values[i + 1]))
            area.add(finite(w2 * y.float_values[i + 2]))
            _ = finite(area.value())
        if n % 2 == 0:
            # Integrate the last three nodes' quadratic over ONLY the last
            # interval. This is SciPy's Cartwright tail, not a last trapezoid.
            var h0 = x.float_values[n - 2] - x.float_values[n - 3]
            var h1 = x.float_values[n - 1] - x.float_values[n - 2]
            var ratio = finite(h1 / h0)
            var fraction = finite(h1 / finite(h0 + h1))
            if ratio == 0.0 or fraction == 0.0:
                raise Error("spacing ratio underflow")
            var scale = sixth(h1)
            var last = finite(scale * (3.0 - fraction))
            var middle = finite(scale * (3.0 + ratio))
            var before = finite(finite(-scale * ratio) * fraction)
            area.add(finite(last * y.float_values[n - 1]))
            area.add(finite(middle * y.float_values[n - 2]))
            area.add(finite(before * y.float_values[n - 3]))
    return jj.Noun(finite(area.value()))


def same(actual: jj.Noun, expected: jj.Noun) raises:
    assert_equal(actual.rank, expected.rank)
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual._dimensions, expected._dimensions)
    assert_equal(actual.int_values, expected.int_values)
    assert_equal(actual.bool_values, expected.bool_values)
    assert_equal(actual.int_value, expected.int_value)
    assert_equal(actual.bool_value, expected.bool_value)
    assert_equal(len(actual.float_values), len(expected.float_values))
    assert_equal(bitcast[DType.uint64](actual.float_value), bitcast[DType.uint64](expected.float_value))
    for i in range(len(actual.float_values)):
        assert_equal(bitcast[DType.uint64](actual.float_values[i]), bitcast[DType.uint64](expected.float_values[i]))


def checked_energy(power_watts: jj.Noun, time_seconds: jj.Noun) raises -> jj.Noun:
    """The caller reuses the borrowed signal; successful/error paths preserve it."""
    var saved_y = power_watts.copy()
    var saved_x = time_seconds.copy()
    var first: jj.Noun
    try:
        first = nonuniform_simpson(power_watts, time_seconds)
    except e:
        same(power_watts, saved_y)
        same(time_seconds, saved_x)
        raise e
    var second = nonuniform_simpson(power_watts, time_seconds)
    same(first, second)
    assert_true(second.is_float64() and second.is_scalar())
    assert_equal(len(second.float_values), 0)
    var saved_result = second.copy()
    first.float_value = 123456.0
    same(power_watts, saved_y)
    same(time_seconds, saved_x)
    same(second, saved_result)
    return second^


def native_contracts() raises:
    var y = jj.Noun(List[Float64]([1.0, 2.0, 4.0]))
    var x = jj.Noun(List[Float64]([0.0, 0.25, 1.0]))
    with assert_raises(contains="one-dimensional"):
        _ = nonuniform_simpson(jj.Noun(1.0), x)
    with assert_raises(contains="one-dimensional"):
        _ = nonuniform_simpson(y, jj.Noun(0.0))
    with assert_raises(contains="one-dimensional"):
        _ = nonuniform_simpson(y.with_shape([1, 3]), x)
    with assert_raises(contains="one-dimensional"):
        _ = nonuniform_simpson(y, x.with_shape([3, 1]))
    with assert_raises(contains="Float64"):
        _ = nonuniform_simpson(jj.Noun(List[Int]([1, 2, 4])), x)
    with assert_raises(contains="Float64"):
        _ = nonuniform_simpson(y, jj.Noun(List[Bool]([False, True, True])))
    var corrupt = y.copy()
    corrupt._dimensions.append(3)
    with assert_raises(contains="malformed"):
        _ = nonuniform_simpson(corrupt, x)
    corrupt = x.copy()
    corrupt.int_values.append(7)
    with assert_raises(contains="malformed"):
        _ = nonuniform_simpson(y, corrupt)
    # Both borrowed operands may refer to the same owned noun.
    var saved_x = x.copy()
    var alias_result = checked_energy(x, x)
    same(x, saved_x)
    assert_equal(alias_result.float_value, 0.5)
    x.float_values[0] = 123.0
    assert_equal(alias_result.float_value, 0.5)


def floats(field: StringSlice) raises -> jj.Noun:
    var data = List[Float64]()
    for word in field.split():
        data.append(bitcast[DType.float64](Int64(Int(word))))
    return jj.Noun.from_owned_float64(data^)


def main() raises:
    native_contracts()
    var args = argv()
    if len(args) == 1:
        # A synthetic irregular power-meter recording, in seconds and watts.
        var time = List[Float64]([0.0, 0.125, 0.5, 1.25, 2.0, 2.25, 3.0])
        var power = List[Float64]([3.0, 4.0, 6.0, 5.0, 4.0, 8.0, 9.0])
        var x = jj.Noun.from_owned_float64(time^)
        var y = jj.Noun.from_owned_float64(power^)
        var energy = checked_energy(y, x)
        print("Irregular power recording: energy (J) =", energy.float_value)
        print("Input samples retained:", y.length(), "native checks: 8 rejections + 1 alias PASS")
        return
    comptime replay_flag = "--replay"
    if len(args) != 2 or args[1] != replay_flag:
        raise Error("usage: signal [--replay]")
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    for line in source.splitlines():
        var fields = line.split("|")
        var x = floats(fields[0])
        var y = floats(fields[1])
        try:
            var result = checked_energy(y, x)
            var saved_result = result.copy()
            y.float_values[0] = -654321.0
            x.float_values[0] = 987654.0
            same(result, saved_result)
            print("ok", bitcast[DType.int64](result.float_value), sep="|")
        except e:
            print("error", e, sep="|")
