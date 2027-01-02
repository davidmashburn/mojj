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
    if z.is_int():
        keep(z.int_value)
    elif z.is_float64():
        if z.length():
            keep(z.float_value if z.is_scalar() else z.float_values[0])
    elif z.length():
        keep(z.bool_value if z.is_scalar() else z.bool_values[0])
    var after = external_call["read_flags", Int32]()
    assert_equal(after, before, String(word))


def observe(y: jj.Noun) raises:
    for raised in [Int32(0), Int32(1)]:
        check["_ bind equal", False](y, raised)
        check["__ bind equal", False](y, raised)
        comptime for mode in range(2):
            comptime optimize = Bool(mode)
            check["equal reflex", optimize](y, raised)
            check["(less bind _) or (__ bind less)", optimize](y, raised)
            check["(less bind _) or (0 bind less)", optimize](y, raised)
            check["unequal reflex", optimize](y, raised)
            check["numpy.any of (unequal reflex)", optimize](y, raised)
            check["equal bind 0", optimize](y, raised)
            check["numpy.any of (equal bind 0)", optimize](y, raised)
            check["equal bind _", optimize](y, raised)
            check["numpy.any of (equal bind _)", optimize](y, raised)
            check["equal bind __", optimize](y, raised)
            check["equal bind (negate _)", optimize](y, raised)
            check["numpy.any of (equal bind __)", optimize](y, raised)
            check["numpy.any of (equal bind (negate _))", optimize](y, raised)
            check["numpy.isposinf or numpy.isneginf", optimize](y, raised)
            check["numpy.any of (numpy.isposinf or numpy.isneginf)", optimize](y, raised)
            check["numpy.signbit", optimize](y, raised)
            check["numpy.any of numpy.signbit", optimize](y, raised)
            if y.is_float64():
                check["negate", optimize](y, raised)
                check["right numpy.copysign ((0 bind minus) of (1.0 bind numpy.copysign))", optimize](y, raised)
                check["numpy.negative", optimize](y, raised)
                check["numpy.absolute", optimize](y, raised)
                check["numpy.copysign bind 1.0", optimize](y, raised)
                check["(less bind 0.0) of (1.0 bind numpy.copysign)", optimize](y, raised)
                check["numpy.sum of ((less bind 0.0) of (1.0 bind numpy.copysign))", optimize](y, raised)
            check["numpy.isnan", optimize](y, raised)
            check["numpy.logical_not", optimize](y, raised)
            check["numpy.isposinf", optimize](y, raised)
            check["numpy.isneginf", optimize](y, raised)
            check["numpy.isinf", optimize](y, raised)
            check["numpy.isfinite", optimize](y, raised)
            check["numpy.isposinf or (equal bind __)", optimize](y, raised)
            check["numpy.isposinf or (equal bind (negate _))", optimize](y, raised)
            check["((equal bind _) or (equal bind __)) nor (unequal reflex)", optimize](y, raised)
            check["((equal bind _) or (equal bind (negate _))) nor (unequal reflex)", optimize](y, raised)
            check["numpy.sum of (((equal bind _) or (equal bind __)) nor (unequal reflex))", optimize](y, raised)
            check["numpy.sum of (((equal bind _) or (equal bind (negate _))) nor (unequal reflex))", optimize](y, raised)
            check["(and insert) of (unequal bind 0) of ravel", optimize](y, raised)
            check["numpy.all", optimize](y, raised)
            check["numpy.any", optimize](y, raised)
            check["(plus bind 0) of sum of (unequal bind 0) of ravel", optimize](y, raised)
            check["numpy.count_nonzero", optimize](y, raised)
            check["numpy.all axis 0", optimize](y, raised)
            check["numpy.any axis 0", optimize](y, raised)
            check["numpy.count_nonzero axis 0", optimize](y, raised)
            check["numpy.any of numpy.logical_not", optimize](y, raised)
            check["numpy.all of numpy.logical_not", optimize](y, raised)
            check["numpy.count_nonzero of numpy.logical_not", optimize](y, raised)
            check["numpy.sum of numpy.logical_not", optimize](y, raised)
            check["numpy.any axis _1 of numpy.logical_not", optimize](y, raised)
            check["numpy.sum axis _1 of numpy.logical_not", optimize](y, raised)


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
        observe(jj.Noun(List[Float64]([x])))
        observe(jj.Noun(List[Float64]([x, 0., -1., x])).with_shape([2, 2]))
    observe(jj.Noun(List[Float64]()).with_shape([2, 0]))
    observe(jj.Noun(Int.MAX))
    observe(jj.Noun(List[Int]([Int.MIN, Int.MIN + 1, 0, Int.MAX])))
    observe(jj.Noun(List[Bool]([False, True])))
    _ = external_call["prepare_flags", Int32](Int32(0))
    print("Predicate phrases preserved the floating-point status.")
