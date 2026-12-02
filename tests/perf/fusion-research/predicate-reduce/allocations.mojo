"""Count aligned runtime allocations within one eager or fused evaluation."""

from std.ffi import external_call
from std.testing import assert_equal, assert_true

from mojj.nouns import Noun
from mojj.numpy_predicates import _Predicate
from mojj.numpy_truth import _Truth
from trial_support import evaluate


def count[predicate: Int, kind: Int, fused: Bool](y: Noun, dtype: String) raises -> UInt64:
    var warm = evaluate[predicate, kind, fused](y)
    var calls: UInt64 = 0
    var bytes: UInt64 = 0
    external_call["start_measuring", NoneType]()
    var result = evaluate[predicate, kind, fused](y)
    external_call["stop_measuring", NoneType](Pointer(to=calls), Pointer(to=bytes))
    assert_true(result.same_shape(warm) and result.dtype == warm.dtype)
    assert_equal(result.int_value, warm.int_value)
    assert_equal(result.bool_value, warm.bool_value)
    print(dtype, y.rank, y.length(), predicate, kind, fused, calls, bytes, sep=",")
    return bytes


def pair[predicate: Int, kind: Int](y: Noun, dtype: String) raises:
    var eager = count[predicate, kind, False](y, dtype)
    var fused = count[predicate, kind, True](y, dtype)
    assert_equal(fused, UInt64(0))
    if not y.is_scalar():
        assert_true(eager >= UInt64(y.length()))


def check(y: Noun, dtype: String) raises:
    pair[_Predicate.NAN, _Truth.ANY](y, dtype)
    pair[_Predicate.SIGN, _Truth.ALL](y, dtype)
    pair[_Predicate.FINITE, _Truth.COUNT](y, dtype)


def main() raises:
    print("dtype,rank,n,predicate,reducer,fused,calls,bytes")
    check(Noun(-0.0), "f")
    for n in [0, 17, 65536]:
        var f = Noun.from_owned_float64(List[Float64](length=n, fill=-1.0))
        var i = Noun(List[Int](length=n, fill=-1))
        var b = Noun(List[Bool](length=n, fill=True))
        if n == 65536:
            f.set_shape([8, 32, 256])
            i.set_shape([8, 32, 256])
            b.set_shape([8, 32, 256])
        check(f, "f")
        check(i, "i")
        check(b, "b")
