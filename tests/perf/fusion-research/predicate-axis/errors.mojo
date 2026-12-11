"""Compare exact producer-first diagnostics and retain eager fallible-producer evaluation."""

from std.testing import assert_equal, assert_raises
from mojj import Expr, Noun
from mojj.nouns import NounDType
from mojj.numpy_predicates import _Predicate
from mojj.numpy_truth import _Truth
from phrases import phrase


def message[p: Int, k: Int, axis: StringLiteral, fused: Bool](y: Noun) -> String:
    try:
        _ = phrase[p, k, axis, fused](y)
    except err:
        return String(err)
    return ""


def invalid[p: Int, k: Int, axis: StringLiteral](y: Noun, expected: String) raises:
    assert_equal(message[p, k, axis, False](y), expected)
    assert_equal(message[p, k, axis, True](y), expected)


def check(y: Noun, expected: String) raises:
    comptime for p in range(_Predicate.SIGN + 1):
        comptime for k in range(_Truth.COUNT + 1):
            invalid[p, k, "0"](y, expected)
            invalid[p, k, "_1"](y, expected)
            invalid[p, k, "9"](y, expected)


def main() raises:
    var f = Noun(List[Float64](length=6, fill=0.0)).with_shape([2, 3])
    f.int_values.append(1)
    check(f, "malformed Float64 noun storage")
    f.rank = Int.MAX
    check(f, "malformed Float64 noun storage")
    var i = Noun(List[Int]([0]))
    i.rank = 8
    check(i, "malformed Int64 noun shape")
    var b = Noun(True)
    b.rank = -1
    check(b, "malformed Bool noun rank")
    var oversized = Noun(List[Float64]()).with_shape([0, 1 << 60, 1])
    oversized.int_values.append(1)
    check(oversized, "numpy predicate input shape byte count overflows Int")
    var rank65 = Noun(1).with_shape(List[Int](length=65, fill=1))
    check(rank65, "numpy predicate input supports at most 64 dimensions")
    var invalid_type = Noun(False)
    invalid_type.dtype = NounDType(89)
    check(invalid_type, "numpy kernel requires a Bool noun")
    var wide = Noun(List[Bool]()).with_shape([0, 0, 1 << 60])
    comptime for p in range(_Predicate.SIGN + 1):
        invalid[p, _Truth.COUNT, "0"](wide, "numpy truth result shape byte count overflows Int")
    var values = Noun(List[Int]([1, Int.MAX])).with_shape([1, 2])
    with assert_raises(contains="Int overflow in square"):
        _ = Expr["numpy.any axis _1 of square"].monad(values)
    with assert_raises(contains="numpy_isnan requires one argument"):
        _ = Expr["numpy.any axis _1 of numpy.isnan"].dyad(values, values)
    print("256 exact diagnostic pairs plus late producer overflow and dyadic valence")
