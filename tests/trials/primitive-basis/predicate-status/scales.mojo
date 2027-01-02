"""Show why rebuilding the angle factors on each call changes float status."""

from std.benchmark import keep
from std.ffi import external_call
from std.memory import bitcast
from std.testing import assert_equal

import mojj as jj


@no_inline
def check[word: StringLiteral, optimize: Bool](
    x: jj.Noun, y: jj.Noun, expected: UInt64, raised: Int32
) raises:
    # Multiplication by one exposes the stored factor without rounding.
    var one = jj.Noun(Float64(1))
    var before = external_call["prepare_flags", Int32](raised)
    var stored = jj.Expr[word, optimize=optimize].monad(one)
    keep(stored.float_value)
    var stored_flags = external_call["read_flags", Int32]()

    var reset = external_call["prepare_flags", Int32](raised)
    var computed = jj.Expr["divide", optimize=optimize].dyad(x, y)
    keep(computed.float_value)
    var computed_flags = external_call["read_flags", Int32]()

    assert_equal(reset, before)
    assert_equal(bitcast[DType.uint64](stored.float_value), expected)
    assert_equal(bitcast[DType.uint64](computed.float_value), expected)
    assert_equal(stored_flags, before)
    assert_equal(computed_flags, before | external_call["inexact_flag", Int32]())


def main() raises:
    var pi = jj.Noun(Float64(3.141592653589793))
    var half_turn = jj.Noun(Int(180))
    for raised in [Int32(0), Int32(1)]:
        comptime for mode in range(2):
            comptime optimize = Bool(mode)
            check["numpy.deg2rad", optimize](pi, half_turn, 0x3F91DF46A2529D39, raised)
            check["numpy.rad2deg", optimize](half_turn, pi, 0x404CA5DC1A63C1F8, raised)
    print("Angle factors match bit for bit, runtime division raises inexact")
