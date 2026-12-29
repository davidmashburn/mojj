"""Classification must leave the caller's floating-point status alone."""

from std.benchmark import keep
from std.ffi import external_call
from std.memory import bitcast
from std.testing import assert_equal

import mojj as jj


@no_inline
def check[word: StringLiteral, optimize: Bool](y: jj.Noun, raised: Int32) raises:
    var before = external_call["prepare_flags", Int32](raised)
    var z = jj.Expr[word, optimize=optimize].monad(y)
    if z.length():
        keep(z.bool_value if z.is_scalar() else z.bool_values[0])
    var after = external_call["read_flags", Int32]()
    assert_equal(after, before, String(word))


def observe(y: jj.Noun) raises:
    for raised in [Int32(0), Int32(1)]:
        check["unequal reflex", False](y, raised)
        check["equal bind 0", False](y, raised)
        comptime for mode in range(2):
            comptime optimize = Bool(mode)
            check["numpy.isnan", optimize](y, raised)
            check["numpy.logical_not", optimize](y, raised)
            check["numpy.isfinite", optimize](y, raised)


def main() raises:
    var bits: List[UInt64] = [
        0, 0x8000000000000000, 1, 0x8000000000000001,
        0x7fefffffffffffff, 0xffefffffffffffff,
        0x7ff0000000000000, 0xfff0000000000000,
        0x7ff0000000000035, 0xfff0000000000211,
        0x7ff8000000000041, 0xfff8000000000042,
    ]
    for value in bits:
        var x = bitcast[DType.float64](value)
        observe(jj.Noun(x))
        observe(jj.Noun(List[Float64]([x, 0., -1., x])).with_shape([2, 2]))
    observe(jj.Noun(List[Float64]()).with_shape([2, 0]))
    _ = external_call["prepare_flags", Int32](Int32(0))
    print("Predicate phrases preserved the floating-point status.")
