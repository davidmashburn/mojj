"""Compare signed-axis alternatives and serialize the complete output and error."""

from std.memory import bitcast
from std.testing import assert_equal

from mojj import Noun
from mojj.numpy_predicates import _Predicate
from mojj.numpy_truth import _Truth
from candidates import Arm, evaluate
from phrases import phrase


def describe(result: Noun) -> String:
    var words = List[String]()
    var dims = List[String]()
    for d in result.dims():
        dims.append(String(d))
    for i in range(result.length()):
        if result.is_int():
            words.append(String(result.int_value if result.is_scalar() else result.int_values[i]))
        else:
            words.append(String(Int(result.bool_value if result.is_scalar() else result.bool_values[i])))
    return ("i" if result.is_int() else "b") + ":" + ",".join(dims) + ":" + ",".join(words)


def observed[arm: Int, predicate: Int, kind: Int](y: Noun, axis: Int) -> String:
    try:
        var result = evaluate[arm, predicate, kind](y, axis)
        return describe(result)
    except err:
        return "error:" + String(err)


def public[predicate: Int, kind: Int, axis: StringLiteral, fused: Bool](y: Noun) -> String:
    try:
        return describe(phrase[predicate, kind, axis, fused](y))
    except err:
        return "error:" + String(err)


def check_phrase[predicate: Int, kind: Int, axis: StringLiteral](y: Noun, expected: String) raises:
    assert_equal(public[predicate, kind, axis, False](y), expected)
    assert_equal(public[predicate, kind, axis, True](y), expected)


def check[predicate: Int, kind: Int](y: Noun, axis: Int) raises -> String:
    var eager = observed[Arm.EAGER, predicate, kind](y, axis)
    assert_equal(observed[Arm.DIRECT, predicate, kind](y, axis), eager)
    assert_equal(observed[Arm.TILED, predicate, kind](y, axis), eager)
    assert_equal(observed[Arm.CONSTANT, predicate, kind](y, axis), eager)
    assert_equal(observed[Arm.GUARDED, predicate, kind](y, axis), eager)
    assert_equal(observed[Arm.STREAM, predicate, kind](y, axis), eager)
    if axis == -2:
        check_phrase[predicate, kind, "_2"](y, eager)
    elif axis == -1:
        check_phrase[predicate, kind, "_1"](y, eager)
    elif axis == 0:
        check_phrase[predicate, kind, "0"](y, eager)
    elif axis == 1:
        check_phrase[predicate, kind, "1"](y, eager)
    return eager^


def numbers(s: StringSlice) raises -> List[Int]:
    var out = List[Int]()
    for item in s.split():
        out.append(Int(item))
    return out^


def main() raises:
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    for line in source.splitlines():
        var tokens = line.split("|")
        var words = numbers(tokens[2])
        var y: Noun
        if tokens[0] == "f":
            var data = List[Float64](capacity=len(words))
            for word in words:
                data.append(bitcast[DType.float64](Int64(word)))
            y = Noun.from_owned_float64(data^)
        elif tokens[0] == "i":
            y = Noun(words)
        else:
            var data = List[Bool](capacity=len(words))
            for word in words:
                data.append(word != 0)
            y = Noun(data)
        y.set_shape(numbers(tokens[1]))
        var axis = Int(tokens[3])
        var out = List[String]()
        comptime for p in range(_Predicate.SIGN + 1):
            comptime for k in range(_Truth.COUNT + 1):
                out.append(check[p, k](y, axis))
        print("|".join(out))
