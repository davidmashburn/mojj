"""Evaluate interpolation on the inputs supplied by holdout.py."""

from std.collections import List
from std.memory import bitcast

from mojj.nouns import Noun
from mojj.numpy_interp import numpy_interp


def number(item: StringSlice) raises -> Float64:
    return bitcast[DType.float64](Int64(Int(item)))


def vector(items: StringSlice) raises -> Noun:
    var values = List[Float64]()
    if items.byte_length():
        for token in items.split(" "):
            values.append(number(token))
    return Noun.from_owned_float64(values^)


def fill(item: StringSlice) raises -> Optional[Float64]:
    if item == "*":
        return None
    return number(item)


def main() raises:
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    for line in source.splitlines():
        var fields = line.split("|")
        var x = vector(fields[1])
        var dims = List[Int]()
        if fields[0].byte_length():
            for item in fields[0].split(" "):
                dims.append(Int(item))
        x.set_shape(dims)
        var output = numpy_interp(
            x, vector(fields[2]), vector(fields[3]), fill(fields[4]), fill(fields[5]),
        )
        var shape = List[String]()
        for extent in output.dims():
            shape.append(String(extent))
        var bits = List[String]()
        if output.is_scalar():
            bits.append(String(bitcast[DType.uint64](output.float_value)))
        else:
            for value in output.float_values:
                bits.append(String(bitcast[DType.uint64](value)))
        print(" ".join(shape), " ".join(bits), sep="|")
