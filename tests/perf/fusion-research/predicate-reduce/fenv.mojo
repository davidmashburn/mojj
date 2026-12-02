"""Observe the native caller's invalid flag across successive classifications."""

from std.benchmark import keep
from std.ffi import external_call
from std.memory import bitcast
from std.testing import assert_equal

from mojj.nouns import Noun
from mojj.numpy_predicates import _Predicate, numpy_isfinite, numpy_isinf, numpy_isnan, numpy_signbit
from mojj.numpy_truth import _Truth
from trial_support import evaluate


@no_inline
def run[p: Int, k: Int, fused: Bool](y: Noun) raises:
    var result = evaluate[p, k, fused](y)
    keep(result.int_value if k == _Truth.COUNT else Int(result.bool_value))


def inspect[p: Int](y: Noun, expected: Int32) raises:
    var mask: Noun
    comptime if p == _Predicate.FINITE:
        mask = numpy_isfinite(y)
    elif p == _Predicate.INFINITE:
        mask = numpy_isinf(y)
    elif p == _Predicate.NAN:
        mask = numpy_isnan(y)
    else:
        mask = numpy_signbit(y)
    if mask.is_scalar():
        keep(mask.bool_value)
    elif mask.length():
        keep(mask.bool_values[0])
    assert_equal(external_call["read_invalid", Int32](), expected)
    comptime for kind in range(_Truth.COUNT + 1):
        run[p, kind, False](y)
        assert_equal(external_call["read_invalid", Int32](), expected)
        run[p, kind, True](y)
        assert_equal(external_call["read_invalid", Int32](), expected)


def main() raises:
    var words: List[UInt64] = [0, 0x8000000000000000, 1, 0x7ff0000000000000,
                               0x7ff8000000000123, 0x7ff0000000000321, 0xfff0000000000123]
    var normal = Noun(-7.25)
    var empty = Noun(List[Float64]())
    for prior in [Int32(0), Int32(1)]:
        for a in words:
            for b in words:
                var pair = Noun(List[Float64]([bitcast[DType.float64](a), bitcast[DType.float64](b)]))
                comptime for p in range(_Predicate.SIGN + 1):
                    external_call["prepare_invalid", NoneType](prior)
                    inspect[p](pair, prior)
                    inspect[p](normal, prior)
                    inspect[p](empty, prior)
    external_call["prepare_invalid", NoneType](Int32(0))
    print("8232 producer and eager/fused observations preserve the caller's invalid flag")
