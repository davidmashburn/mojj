"""Read encoded Float64 data, weights, axis and keepdims. Return shape and binary64 words."""

from std.memory import bitcast
from mojj.nouns import Noun
from mojj.numpy_average import numpy_average


def noun(text: StringSlice) raises -> Noun:
    var fields = text.split("/")
    var dims = List[Int]()
    for token in fields[0].split():
        dims.append(Int(token))
    var values = List[Float64]()
    for token in fields[1].split():
        values.append(bitcast[DType.float64](Int64(Int(token))))
    var out = Noun.from_owned_float64(values^)
    out.set_shape(dims)
    return out^


def row(text: StringSlice) raises -> String:
    var fields = text.split("|")
    var y = noun(fields[2])
    var axis = Optional[Int](None)
    if not (fields[0] == "all"):
        axis = Int(fields[0])
    var keepdims = fields[1] == "1"
    var result: Noun
    if fields[3] == "-":
        result = numpy_average(y, axis, keepdims=keepdims)
    else:
        var weights = noun(fields[3])
        result = numpy_average(y, axis, weights=weights, keepdims=keepdims)
    var dims = List[String]()
    var words = List[String]()
    for d in result.dims():
        dims.append(String(d))
    for i in range(result.length()):
        var value = result.float_value if result.is_scalar() else result.float_values[i]
        words.append(String(bitcast[DType.int64](value)))
    return " ".join(dims) + "|" + " ".join(words)


def main() raises:
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    for line in source.splitlines():
        try:
            print(row(line))
        except error:
            if "zero" in String(error):
                print("zero")
            else:
                print("error")
