"""Compare full scalar results and errors for all twelve public phrase compositions."""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj.nouns import Noun, NounDType
from mojj.numpy_predicates import _Predicate
from mojj.numpy_truth import _Truth, numpy_all, numpy_any, numpy_count_nonzero
from mojj.strings import Expr
from mojj.verbs import Squared
from trial_support import evaluate


def observed[predicate: Int, kind: Int, fused: Bool](a: Noun) -> String:
    try:
        var result = evaluate[predicate, kind, fused](a)
        if result.is_scalar():
            if result.is_int():
                return "i" + String(result.int_value)
            if result.is_bool():
                return "b" + String(Int(result.bool_value))
        return "unexpected result shape or dtype"
    except err:
        return "error|" + String(err)


def compare[predicate: Int, kind: Int](a: Noun) raises -> String:
    var eager = observed[predicate, kind, False](a)
    assert_equal(observed[predicate, kind, True](a), eager)
    return eager^


def reductions[predicate: Int](a: Noun, mut out: List[String]) raises:
    out.append(compare[predicate, _Truth.ANY](a))
    out.append(compare[predicate, _Truth.ALL](a))
    out.append(compare[predicate, _Truth.COUNT](a))


def check(a: Noun) raises -> List[String]:
    var out = List[String]()
    reductions[_Predicate.FINITE](a, out)
    reductions[_Predicate.INFINITE](a, out)
    reductions[_Predicate.NAN](a, out)
    reductions[_Predicate.SIGN](a, out)
    return out^


def diagnostics(a: Noun, message: String) raises:
    var results = check(a)
    for result in results:
        assert_equal(result, "error|" + message)


def integers(s: StringSlice) raises -> List[Int]:
    var words = List[Int]()
    for token in s.split():
        words.append(Int(token))
    return words^


def main() raises:
    # Squared is an ordinary fallible producer. Its final atom still raises
    # even if the first atom would decide a lazy any or all.
    with assert_raises(contains="Int overflow in square"):
        _ = numpy_any(Squared.monad(Noun(List[Int]([1, Int.MAX]))))
    with assert_raises(contains="Int overflow in square"):
        _ = numpy_all(Squared.monad(Noun(List[Int]([0, Int.MAX]))))
    with assert_raises(contains="Int overflow in square"):
        _ = numpy_count_nonzero(Squared.monad(Noun(List[Int]([1, Int.MAX]))))
    assert_true(numpy_any(Squared.monad(Noun(List[Int]([0, 3])))).bool_value)
    with assert_raises(contains="Int overflow in square"):
        _ = Expr["numpy_any of square"].monad(Noun(List[Int]([1, Int.MAX])))
    with assert_raises(contains="Int overflow in square"):
        _ = Expr["numpy_all of square"].monad(Noun(List[Int]([0, Int.MAX])))
    with assert_raises(contains="Int overflow in square"):
        _ = Expr["numpy_count_nonzero of square"].monad(Noun(List[Int]([1, Int.MAX])))
    var f = Noun(0.0)
    f.int_values.append(1)
    diagnostics(f, "malformed Float64 noun storage")
    var i = Noun(List[Int]([1]))
    i._dimensions.append(1)
    diagnostics(i, "malformed Int64 noun shape")
    var b = Noun(True)
    b.rank = -1
    diagnostics(b, "malformed Bool noun rank")
    var high_rank = Noun(List[Int]([1])).with_shape(List[Int](length=65, fill=1))
    diagnostics(high_rank, "numpy predicate input supports at most 64 dimensions")
    var huge = Noun(List[Float64]()).with_shape([0, Int.MAX, 2])
    diagnostics(huge, "numpy predicate input shape byte count overflows Int")
    huge = Noun(List[Float64]()).with_shape([0, 1 << 60, 1])
    diagnostics(huge, "numpy predicate input shape byte count overflows Int")
    var valid = Noun(List[Bool]()).with_shape([0, 1 << 60, 1])
    assert_equal(check(valid)[0], "b0")
    # The predicate's NumPy shape check precedes its foreign-storage check.
    huge.int_values.append(1)
    diagnostics(huge, "numpy predicate input shape byte count overflows Int")
    var unknown = Noun(False)
    unknown.dtype = NounDType(701)
    diagnostics(unknown, "numpy kernel requires a Bool noun")
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    for line in source.splitlines():
        var fields = line.split("|")
        var words = integers(fields[2])
        var a: Noun
        if fields[0] == "f":
            var values = List[Float64](capacity=len(words))
            for word in words:
                values.append(bitcast[DType.float64](Int64(word)))
            a = Noun.from_owned_float64(values^)
        elif fields[0] == "i":
            a = Noun(words)
        else:
            assert_true(fields[0] == "b")
            var values = List[Bool](capacity=len(words))
            for word in words:
                values.append(word != 0)
            a = Noun(values)
        a.set_shape(integers(fields[1]))
        print(" ".join(check(a)))
