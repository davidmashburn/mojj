"""Read exact integer/Float64 bit patterns and emit both insertion bounds."""

from std.collections import List
from std.memory import bitcast

from mojj.nouns import Noun
from mojj.numpy_searchsorted import NumpySearchSide, numpy_searchsorted


def ints(field: StringSlice) raises -> List[Int]:
    var out = List[Int]()
    if field.byte_length():
        for token in field.split(" "):
            out.append(Int(token))
    return out^


def noun(is_float: Bool, field: StringSlice) raises -> Noun:
    var words = ints(field)
    if not is_float:
        return Noun(words)
    var data = List[Float64](capacity=len(words))
    for word in words:
        data.append(bitcast[DType.float64](Int64(word)))
    return Noun.from_owned_float64(data^)


def field(data: List[Int]) -> String:
    var out = List[String]()
    for item in data:
        out.append(String(item))
    return " ".join(out)


def main() raises:
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    for line in source.splitlines():
        var fields = line.split("|")
        var is_float = fields[0] == "f"
        var a = noun(is_float, fields[1])
        var v = noun(is_float, fields[3])
        v.set_shape(ints(fields[2]))
        for side in [NumpySearchSide.LEFT, NumpySearchSide.RIGHT]:
            var out = numpy_searchsorted(a, v, side)
            if not out.is_int():
                raise Error("expected Int64 result")
            print(field(out.dims()), String(out.int_value) if out.is_scalar() else field(out.int_values), sep="|")
