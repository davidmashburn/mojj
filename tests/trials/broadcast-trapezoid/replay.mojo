"""Native ownership/contract controls and a binary64 differential protocol."""

from std.memory import bitcast
from std.sys import argv
from std.testing import assert_equal, assert_raises, assert_true

import mojj as jj
from trial import Rule, integrate, recording


comptime TOTAL = "total"
comptime PREFIX = "prefix"
comptime PREFIX_ZERO = "prefix-zero"
comptime REPLAY = "--replay"


def same(actual: jj.Noun, expected: jj.Noun) raises:
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.rank, expected.rank)
    assert_equal(actual.dims(), expected.dims())
    assert_equal(len(actual.float_values), len(expected.float_values))
    assert_equal(actual.int_values, expected.int_values)
    assert_equal(actual.bool_values, expected.bool_values)
    if actual.is_scalar():
        assert_equal(bitcast[DType.uint64](actual.float_value), bitcast[DType.uint64](expected.float_value))
    for i in range(len(actual.float_values)):
        assert_equal(bitcast[DType.uint64](actual.float_values[i]), bitcast[DType.uint64](expected.float_values[i]))


def change(mut value: jj.Noun):
    if value.is_scalar():
        value.float_value = 12345.
    elif len(value.float_values):
        value.float_values[0] = 12345.


def checked(mut y: jj.Noun, mut x: jj.Noun, rule: Rule, axis: Int) raises -> jj.Noun:
    """Two calls preserve operands; outputs and later input mutations are independent."""
    var saved_y = y.copy()
    var saved_x = x.copy()
    var first = integrate(y, x, rule, axis)
    var second = integrate(y, x, rule, axis)
    same(first, second)
    same(y, saved_y)
    same(x, saved_x)
    var saved_result = second.copy()
    change(first)
    same(second, saved_result)
    same(y, saved_y)
    same(x, saved_x)
    change(y)
    change(x)
    same(second, saved_result)
    return second^


def native_contracts() raises:
    var pair = recording()
    var y = pair[0].copy()
    var x = pair[1].copy()
    var before_y = y.copy()
    var before_x = x.copy()
    # Public calls intentionally reject shaped coordinates; the local adapter gathers.
    with assert_raises(contains="one-dimensional"):
        _ = jj.numpy_trapezoid(y, 1, x=x)
    with assert_raises(contains="one-dimensional"):
        _ = jj.scipy_integrate_cumulative_trapezoid(y, x, axis=1)
    var malformed = y.copy()
    malformed._dimensions[1] = 7
    with assert_raises(contains="malformed"):
        _ = integrate(malformed, x, Rule.TOTAL, 1)
    malformed = x.copy()
    malformed.int_values.append(7)
    with assert_raises(contains="malformed"):
        _ = integrate(y, malformed, Rule.PREFIX, 1)
    with assert_raises(contains="Float64"):
        _ = integrate(jj.Noun(List[Int]([1, 2])), jj.Noun(List[Float64]([0., 1.])), Rule.TOTAL)
    with assert_raises(contains="Float64"):
        _ = integrate(jj.Noun(List[Float64]([1., 2.])), jj.Noun(List[Bool]([False, True])), Rule.PREFIX)
    var too_large = jj.Noun(List[Float64]()).with_shape([0, Int.MAX // 8 + 1])
    with assert_raises(contains="byte count"):
        _ = integrate(too_large, jj.Noun(List[Float64]()), Rule.TOTAL)
    same(y, before_y)
    same(x, before_x)

    # Ordinary shared vector: the public whole-array path is the control.
    var grid = jj.Noun(List[Float64]([0., .125, .5, 1.25, 2., 3.]))
    same(integrate(y, grid, Rule.TOTAL, 1), jj.numpy_trapezoid(y, 1, x=grid))
    same(integrate(y, grid, Rule.PREFIX, -2), jj.scipy_integrate_cumulative_trapezoid(y, grid, axis=-2))
    same(integrate(y, grid, Rule.PREFIX_ZERO, 1), jj.scipy_integrate_cumulative_trapezoid(y, grid, axis=1, initial=0.))

    # Reusing the exact same noun for both borrowed operands is valid.
    var alias_snapshot = grid.copy()
    var alias = integrate(grid, grid, Rule.PREFIX_ZERO)
    same(grid, alias_snapshot)
    assert_equal(alias.float_values, [0., .0078125, .125, .78125, 2., 4.5])
    change(grid)
    assert_equal(alias.float_values[len(alias.float_values) - 1], 4.5)
    var first = integrate(y, x, Rule.TOTAL, 1)
    var second = integrate(y, x, Rule.PREFIX_ZERO, -2)
    var kept = second.copy()
    change(first)
    same(second, kept)


def floats(shape: StringSlice, bits: StringSlice) raises -> jj.Noun:
    var values = List[Float64]()
    for token in bits.split():
        values.append(bitcast[DType.float64](Int64(Int(token))))
    var dims = List[Int]()
    for token in shape.split():
        dims.append(Int(token))
    var result = jj.Noun.from_owned_float64(values^)
    result.set_shape(dims)
    return result^


def encoded(value: jj.Noun) raises -> String:
    assert_true(value.is_float64())
    var dims = List[String]()
    for d in value.dims():
        dims.append(String(d))
    var values = List[String]()
    if value.is_scalar():
        values.append(String(bitcast[DType.int64](value.float_value)))
    else:
        for item in value.float_values:
            values.append(String(bitcast[DType.int64](item)))
    return "float64|" + String(value.rank) + "|" + " ".join(dims) + "|" + " ".join(values)


def main() raises:
    native_contracts()
    var args = argv()
    if len(args) == 1:
        var pair = recording()
        var y = pair[0].copy()
        var x = pair[1].copy()
        var energy = integrate(y, x, Rule.TOTAL, 1)
        var prefix = integrate(y, x, Rule.PREFIX_ZERO, -2)
        print("Recording joules (shape", energy.dims(), "):", energy.float_values)
        print("Cumulative shape:", prefix.dims())
        print("Native controls: 7 rejections, shared-vector control, alias and ownership PASS")
        return
    if len(args) != 2 or args[1] != REPLAY:
        raise Error("usage: replay [--replay]")
    var rows: String
    with open("/dev/stdin", "r") as stream:
        rows = stream.read()
    for row in rows.splitlines():
        var fields = row.split("|")
        try:
            var rule = Rule.TOTAL
            if fields[0] == PREFIX:
                rule = Rule.PREFIX
            elif fields[0] == PREFIX_ZERO:
                rule = Rule.PREFIX_ZERO
            elif not fields[0] == TOTAL:
                raise Error("unknown integration rule")
            var y = floats(fields[2], fields[3])
            var x = floats(fields[4], fields[5])
            print("ok|" + encoded(checked(y, x, rule, Int(fields[1]))))
        except error:
            print("error|", error, sep="")
