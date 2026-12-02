"""Run gradient on exact Float64 bit patterns supplied by holdout.py."""

from std.collections import List
from std.memory import bitcast

from mojj.nouns import Noun
from mojj.numpy_gradient import numpy_gradient


def _decode(values: StringSlice) raises -> Noun:
    var result = List[Float64]()
    for atom in values.split(" "):
        result.append(bitcast[DType.float64](Int64(Int(atom))))
    return Noun.from_owned_float64(result^)


def main() raises:
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    for line in source.splitlines():
        var fields = line.split("|")
        var order = Int(fields[0])
        var y = _decode(fields[1])
        var x = _decode(fields[2])
        var gradient: Noun
        if x.length() == 1:
            gradient = numpy_gradient(y, x.float_values[0], edge_order=order)
        else:
            gradient = numpy_gradient(y, x, edge_order=order)
        var bits = List[String](capacity=gradient.length())
        for atom in gradient.float_values:
            bits.append(String(bitcast[DType.uint64](atom)))
        print(" ".join(bits))
