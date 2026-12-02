"""Preserve the caller's invalid status on contiguous, strided and empty axes."""

from std.benchmark import keep
from std.ffi import external_call
from std.memory import bitcast
from std.testing import assert_equal
from mojj import Noun
from mojj.numpy_predicates import _Predicate
from mojj.numpy_truth import _Truth
from phrases import phrase


@no_inline
def observe[p: Int, k: Int, axis: StringLiteral, fused: Bool](y: Noun, prior: Int32) raises:
    var result = phrase[p, k, axis, fused](y)
    if result.length():
        comptime if k == _Truth.COUNT:
            keep(result.int_value if result.is_scalar() else result.int_values[0])
        else:
            keep(result.bool_value if result.is_scalar() else result.bool_values[0])
    assert_equal(external_call["read_invalid", Int32](), prior)


def check(y: Noun, prior: Int32) raises:
    comptime for p in range(_Predicate.SIGN + 1):
        comptime for k in range(_Truth.COUNT + 1):
            observe[p, k, "_1", False](y, prior)
            observe[p, k, "_1", True](y, prior)
            observe[p, k, "0", False](y, prior)
            observe[p, k, "0", True](y, prior)


def main() raises:
    var words: List[UInt64] = [
        0,
        0x8000000000000000,
        1,
        0x7FF0000000000000,
        0x7FF8000000000041,
        0x7FF0000000000035,
        0xFFF0000000000211,
    ]
    var normal = Noun(List[Float64]([1.0, -2.0])).with_shape([1, 2])
    var empty = Noun(List[Float64]()).with_shape([2, 0])
    for prior in [Int32(0), Int32(1)]:
        for a in words:
            for b in words:
                var data = Noun(
                    List[Float64]([bitcast[DType.float64](a), 0.0, -7.2, bitcast[DType.float64](b)])
                ).with_shape([2, 2])
                external_call["prepare_invalid", NoneType](prior)
                check(data, prior)
                check(normal, prior)
                check(empty, prior)
    external_call["prepare_invalid", NoneType](Int32(0))
    print("14112 public axis observations preserved FE_INVALID")
