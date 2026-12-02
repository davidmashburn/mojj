"""Evaluate take on the shapes, indices and exact data bits from holdout.py."""

from std.collections import List
from std.memory import bitcast

from mojj.nouns import Noun
from mojj.numpy_take import NumpyTakeMode, numpy_take


def ints(field: StringSlice) raises -> List[Int]:
    var result = List[Int]()
    if field.byte_length():
        for token in field.split(" "):
            result.append(Int(token))
    return result^


def main() raises:
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    for line in source.splitlines():
        var fields = line.split("|")
        var values = List[Float64]()
        for word in ints(fields[1]):
            values.append(bitcast[DType.float64](Int64(word)))
        var a = Noun.from_owned_float64(values^)
        a.set_shape(ints(fields[0]))
        var indices = Noun(ints(fields[3]))
        indices.set_shape(ints(fields[2]))
        var axis: Optional[Int] = None
        if String(fields[4]) != "*":
            axis = Int(fields[4])
        var mode = NumpyTakeMode.RAISE
        if fields[5] == "wrap":
            mode = NumpyTakeMode.WRAP
        elif fields[5] == "clip":
            mode = NumpyTakeMode.CLIP
        try:
            var output = numpy_take(a, indices, axis, mode=mode)
            var dims = List[String]()
            for item in output.dims():
                dims.append(String(item))
            var bits = List[String]()
            if output.is_scalar():
                bits.append(String(bitcast[DType.uint64](output.float_value)))
            else:
                for value in output.float_values:
                    bits.append(String(bitcast[DType.uint64](value)))
            print(" ".join(dims), " ".join(bits), sep="|")
        except e:
            print("error", e, sep="|")
