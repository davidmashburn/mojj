"""Observe mask elision and retained eager fallback on tested axis layouts."""

from std.ffi import external_call
from std.testing import assert_equal, assert_true
from mojj import Noun
from mojj.numpy_predicates import _Predicate
from mojj.numpy_truth import _Truth
from phrases import phrase


def measured[p: Int, k: Int, axis: StringLiteral, fused: Bool](y: Noun, dtype: String) raises -> UInt64:
    var expected = phrase[p, k, axis, fused](y)
    var calls: UInt64 = 0
    var bytes: UInt64 = 0
    external_call["start_measuring", NoneType]()
    var result = phrase[p, k, axis, fused](y)
    external_call["stop_measuring", NoneType](Pointer(to=calls), Pointer(to=bytes))
    assert_true(result.same_shape(expected) and result.dtype == expected.dtype)
    assert_equal(result.int_values, expected.int_values)
    assert_equal(result.bool_values, expected.bool_values)
    print(dtype, y.rank, y.length(), p, k, axis, fused, calls, bytes, sep=",")
    return bytes


def pair[p: Int, k: Int, axis: StringLiteral](y: Noun, dtype: String, eliminated_mask: Bool) raises:
    var eager = measured[p, k, axis, False](y, dtype)
    var compiled = measured[p, k, axis, True](y, dtype)
    if eliminated_mask:
        assert_true(eager >= compiled + UInt64(y.length()))
    else:
        assert_equal(eager, compiled)


def main() raises:
    print("dtype,rank,n,predicate,reducer,axis,fused,calls,bytes")
    var dims: List[Int] = [9, 521, 1]
    var f = Noun(List[Float64](length=4689, fill=1.0)).with_shape(dims)
    var i = Noun(List[Int](length=4689, fill=1)).with_shape(dims)
    var b = Noun(List[Bool](length=4689, fill=True)).with_shape(dims)
    pair[_Predicate.NAN, _Truth.ANY, "_2"](f, "f", True)
    pair[_Predicate.FINITE, _Truth.COUNT, "1"](f, "f", True)
    pair[_Predicate.SIGN, _Truth.ALL, "_2"](i, "i", True)
    pair[_Predicate.NAN, _Truth.ANY, "0"](f, "f", False)
    pair[_Predicate.FINITE, _Truth.COUNT, "0"](f, "f", False)
    pair[_Predicate.SIGN, _Truth.ALL, "0"](i, "i", False)
    pair[_Predicate.FINITE, _Truth.COUNT, "0"](i, "i", True)
    pair[_Predicate.SIGN, _Truth.ALL, "0"](b, "b", True)
