"""Evaluate take on the shapes, indices and exact data bits from holdout.py."""

from std.collections import List
from std.memory import bitcast

from mojj.nouns import Noun
from mojj.numpy_take import NumpyTakeMode, numpy_take
from mojj.numpy_take_along_axis import numpy_take_along_axis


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
        var words = ints(fields[1])
        var a: Noun
        if fields[6] == "int64":
            a = Noun(words)
        elif fields[6] == "bool":
            var values = List[Bool](capacity=len(words))
            for word in words:
                values.append(word != 0)
            a = Noun(values)
        else:
            var values = List[Float64](capacity=len(words))
            for word in words:
                values.append(bitcast[DType.float64](Int64(word)))
            a = Noun.from_owned_float64(values^)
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
            var output = (numpy_take_along_axis(a, indices, axis) if fields[5] == "along"
                          else numpy_take(a, indices, axis, mode=mode))
            var dims = List[String]()
            for item in output.dims():
                dims.append(String(item))
            var bits = List[String]()
            for i in range(output.length()):
                if output.is_float64():
                    var x = output.float_value if output.is_scalar() else output.float_values[i]
                    bits.append(String(bitcast[DType.uint64](x)))
                elif output.is_int():
                    var x = output.int_value if output.is_scalar() else output.int_values[i]
                    bits.append(String(UInt64(x)))
                else:
                    var x = output.bool_value if output.is_scalar() else output.bool_values[i]
                    bits.append(String(Int(x)))
            var dtype = "bool" if output.is_bool() else ("int64" if output.is_int() else "float64")
            print(dtype, " ".join(dims), " ".join(bits), sep="|")
        except e:
            print("error", e, sep="|")
