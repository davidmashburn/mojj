"""Read C-order shapes, Float64 bit patterns, and axes from holdout.py."""

from std.collections import List
from std.memory import bitcast

from mojj.nouns import Noun
from mojj.scipy_softmax import scipy_special_log_softmax, scipy_special_softmax


def answer[logarithmic: Bool](y: Noun, axis: Optional[Int]) -> String:
    try:
        var result = scipy_special_log_softmax(y, axis) if logarithmic else scipy_special_softmax(y, axis)
        var shape = List[String]()
        for extent in result.dims():
            shape.append(String(extent))
        var bits = List[String]()
        for i in range(result.length()):
            var value = result.float_value if result.is_scalar() else result.float_values[i]
            bits.append(String(bitcast[DType.uint64](value)))
        return String("ok|", " ".join(shape), "|", " ".join(bits))
    except err:
        return String("error|", err)


def main() raises:
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    for line in source.splitlines():
        var fields = line.split("|")
        var dims = List[Int]()
        if fields[0].byte_length():
            for token in fields[0].split(" "):
                dims.append(Int(token))
        var values = List[Float64]()
        if fields[1].byte_length():
            for token in fields[1].split(" "):
                values.append(bitcast[DType.float64](Int64(Int(token))))
        var y = Noun.from_owned_float64(values^)
        y.set_shape(dims)
        var axis: Optional[Int] = None
        if String(fields[2]) != "*":
            axis = Int(fields[2])
        print(answer[False](y, axis), answer[True](y, axis), sep=";")
