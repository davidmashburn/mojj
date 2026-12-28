"""A shared point-free Clenshaw fold for two scaled Bessel words.

Run with --fp-mode contract=off. Scalar scope, coefficient costs, and the
restricted exact I1e coordinates are described in clenshaw.md.
"""

from std.collections import List
from std.math import fma, isfinite
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

import mojj as jj
from mojj._i0e import _I0E_A, _I0E_B
from mojj._i1e import _I1E_A, _I1E_B


# A record is [coordinate, coefficient, padding]. The accumulator is
# [b0, b1, b2]. Only the first two fields of each record are read.
comptime RECORDS = "((append bind 0.0) rank 1) of (append rank 0)"
comptime PRODUCT = "(head of left) times (head of right)"
comptime NEXT = "((" + PRODUCT + ") minus ((1 bind gather) of right)) plus ((1 bind gather) of left)"
comptime STEP = "(" + NEXT + ") append ((0 1 bind gather) of right)"
# Insert folds right to left. Reversal restores the table's stored order;
# appending the all-zero row supplies the initial [b0, b1, b2] state.
comptime FOLD = "((" + STEP + ") insert) of (append bind 0.0 0.0 0.0) of reverse"
comptime FINISH = "(0.5 bind times) of (head minus tail)"
comptime LOWER_COORDINATE = "(minus bind 2.0) of (divide bind 2.0)"
comptime UPPER_COORDINATE = "(minus bind 2.0) of (32.0 bind divide)"


def _coefficients[first_order: Bool, upper: Bool]() -> jj.Noun:
    # These loops only copy existing constant data; they do no evaluation.
    var values = List[Float64]()
    comptime if first_order:
        comptime if upper:
            comptime for i in range(25):
                values.append(rebind[Float64](_I1E_B[i]))
        else:
            comptime for i in range(29):
                values.append(rebind[Float64](_I1E_A[i]))
    else:
        comptime if upper:
            comptime for i in range(25):
                values.append(rebind[Float64](_I0E_B[i]))
        else:
            comptime for i in range(30):
                values.append(rebind[Float64](_I0E_A[i]))
    return jj.Noun(values^)


def _clenshaw[optimize: Bool](coordinate: jj.Noun, coefficients: jj.Noun) raises -> jj.Noun:
    var records = jj.Expr[RECORDS, optimize=optimize].dyad(coordinate, coefficients)
    var state = jj.Expr[FOLD, optimize=optimize].monad(records)
    return jj.Expr[FINISH, optimize=optimize].monad(state)


def _segment[first_order: Bool, upper: Bool, optimize: Bool](
    coordinate: jj.Noun, magnitude: jj.Noun,
) raises -> jj.Noun:
    var value = _clenshaw[optimize](coordinate, _coefficients[first_order, upper]())
    comptime if upper:
        var root = jj.Expr["sqrt", optimize=optimize].monad(magnitude)
        return jj.Expr["divide", optimize=optimize].dyad(value, root)
    elif first_order:
        return jj.Expr["times", optimize=optimize].dyad(value, magnitude)
    else:
        return value^


def _i1e_coordinate(coordinate: jj.Noun) raises:
    var t = coordinate.as_float()
    if not (t == 0.0 or t == -2.0 or t == -1.0 or t == -0.5 or
            t == 0.5 or t == 1.0 or t == 2.0):
        raise Error("clenshaw I1e requires coordinate 0, +/-0.5, +/-1, or +/-2")


def _positive[first_order: Bool, optimize: Bool](magnitude: jj.Noun) raises -> jj.Noun:
    if magnitude.as_float() <= 8.0:
        var coordinate = jj.Expr[LOWER_COORDINATE, optimize=optimize].monad(magnitude)
        comptime if first_order:
            _i1e_coordinate(coordinate)
        return _segment[first_order, False, optimize](coordinate, magnitude)
    var coordinate = jj.Expr[UPPER_COORDINATE, optimize=optimize].monad(magnitude)
    comptime if first_order:
        _i1e_coordinate(coordinate)
    return _segment[first_order, True, optimize](coordinate, magnitude)


def derived[first_order: Bool, optimize: Bool](source: jj.Noun) raises -> jj.Noun:
    # The host handles validation and segment/zero/sign dispatch. Every
    # numerical stage, including coordinate mapping, is an ordinary Expr.
    if not source.is_float64():
        raise Error("clenshaw requires Float64 storage")
    if source.rank != 0 or source.length() != 1:
        raise Error("clenshaw requires a scalar")
    var x = source.as_float()
    if not isfinite(x):
        raise Error("clenshaw requires a finite scalar")
    if x == 0.0:
        return jj.Noun(0.0 if first_order else 1.0)
    var magnitude = jj.Expr["abs", optimize=optimize].monad(source)
    var result = _positive[first_order, optimize](magnitude)
    comptime if first_order:
        if x < 0.0:
            return jj.Expr["minus", optimize=optimize].monad(result)
    return result^


def _same(actual: jj.Noun, expected: jj.Noun, label: String) raises:
    assert_true(actual.is_float64() and expected.is_float64(), label)
    assert_equal(actual.dims(), expected.dims(), label)
    assert_equal(actual.length(), expected.length(), label)
    for i in range(expected.length()):
        assert_equal(
            bitcast[DType.uint64](actual.at(i).as_float()),
            bitcast[DType.uint64](expected.at(i).as_float()), label,
        )


def _case[first_order: Bool](x: Float64) raises:
    var source = jj.Noun(x)
    var before = source.copy()
    var native: jj.Noun
    comptime if first_order:
        native = jj.scipy_special_i1e(source)
    else:
        native = jj.scipy_special_i0e(source)
    _same(derived[first_order, True](source), native, "optimized")
    _same(derived[first_order, False](source), native, "recursive")
    _same(source, before, "input unchanged")


def _fixtures() raises:
    var tiny = bitcast[DType.float64](UInt64(1))
    var smallest_normal = bitcast[DType.float64](UInt64(0x0010000000000000))
    var largest = bitcast[DType.float64](UInt64(0x7fefffffffffffff))
    var below_eight = bitcast[DType.float64](UInt64(0x401fffffffffffff))
    var above_eight = bitcast[DType.float64](UInt64(0x4020000000000001))
    for x in List[Float64]([
        -0.0, 0.0, -tiny, tiny, -smallest_normal, smallest_normal,
        -largest, largest, -100.0, -32.0, -16.0, -8.0, -1.5,
        0.125, 0.5, 1.0, 1.5, 2.0, 3.0, 4.0, 5.0, 6.0, 7.5,
        below_eight, 8.0, above_eight, 10.0, 16.0, 32.0, 100.0, 1.0e20,
    ]):
        _case[False](x)
    # Lower coordinates include every admitted value. Upper coordinates
    # include +1, +0.5, 0, -0.5, -1, and rounded -2 at the largest input.
    for x in List[Float64]([
        -0.0, 0.0, -tiny, tiny, -smallest_normal, smallest_normal,
        -largest, largest, -32.0, -16.0, -8.0, -6.0, -5.0, -4.0,
        -3.0, -2.0, 2.0, 3.0, 4.0, 5.0, 6.0, 8.0,
        10.666666666666666, 12.8, 16.0, 21.333333333333332, 32.0,
    ]):
        _case[True](x)


def _boundaries[optimize: Bool]() raises:
    with assert_raises(contains="Float64"):
        _ = derived[False, optimize](jj.Noun(1))
    with assert_raises(contains="scalar"):
        _ = derived[False, optimize](jj.Noun(List[Float64]([1.0])))
    with assert_raises(contains="finite"):
        _ = derived[False, optimize](jj.Noun(bitcast[DType.float64](UInt64(0x7ff0000000000000))))
    with assert_raises(contains="finite"):
        _ = derived[True, optimize](jj.Noun(bitcast[DType.float64](UInt64(0x7ff8000000000042))))
    with assert_raises(contains="coordinate"):
        _ = derived[True, optimize](jj.Noun(1.5))

    # A portable single-step obstruction: the exact product is 1 - e^2.
    # Split multiplication rounds it to one before subtracting one.
    var e = Float64(1.0) / Float64(1 << 27)
    var record = jj.Noun(List[Float64]([1.0 + e, 0.0, 0.0]))
    var state = jj.Noun(List[Float64]([1.0 - e, 1.0, 0.0]))
    var split = jj.Expr[STEP, optimize=optimize].dyad(record, state)
    _same(jj.Expr["head", optimize=optimize].monad(split), jj.Noun(0.0), "split residual")
    _same(jj.Noun(fma(1.0 + e, 1.0 - e, -1.0)), jj.Noun(-e * e), "fused residual")


def _table_witness[optimize: Bool]() raises:
    # Report this out-of-domain comparison without requiring a mismatch
    # from every platform/build. The algebraic witness above is enforced.
    var source = jj.Noun(1.5)
    var coordinate = jj.Expr[LOWER_COORDINATE, optimize=optimize].monad(source)
    var split = _segment[True, False, optimize](coordinate, source)
    var fused = jj.scipy_special_i1e(source)
    print("I1e(1.5), optimize=", optimize,
          ": split bits=", bitcast[DType.uint64](split.as_float()),
          ", native explicit-FMA bits=", bitcast[DType.uint64](fused.as_float()))


def main() raises:
    _fixtures()
    _boundaries[True]()
    _boundaries[False]()
    _table_witness[True]()
    _table_witness[False]()
    print("Clenshaw: 31 I0e and 27 admitted I1e scalars match native bits in both Expr modes.")
    print("Checked scalar/type/finite/coordinate guards and a portable split/FMA residual witness.")
