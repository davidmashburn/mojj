"""Evaluate extrema on repeated binary64 patterns from the pinned differential."""

from std.collections import List
from std.memory import bitcast
from mojj.nouns import Noun, shape_size
from mojj.numpy_extrema import numpy_max, numpy_min


def result[minimum: Bool](y: Noun, axis: Optional[Int], keep: Bool) raises -> String:
    try:
        var out: Noun
        comptime if minimum:
            out = numpy_min(y, axis, keepdims=keep)
        else:
            out = numpy_max(y, axis, keepdims=keep)
        var dims = List[String]()
        for dim in out.dims():
            dims.append(String(dim))
        var words = List[String]()
        if out.is_scalar():
            words.append(String(bitcast[DType.uint64](out.float_value)))
        else:
            for x in out.float_values:
                words.append(String(bitcast[DType.uint64](x)))
        return " ".join(dims) + ":" + " ".join(words)
    except err:
        return String(err)


def main() raises:
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    for line in source.splitlines():
        var fields = line.split("|")
        var dims = List[Int]()
        for token in fields[0].split():
            dims.append(Int(token))
        var axis: Optional[Int] = None
        if String(fields[1]) != "*":
            axis = Int(fields[1])
        var keep = String(fields[2]) == "1"
        var pattern = List[Float64]()
        for token in fields[3].split():
            pattern.append(bitcast[DType.float64](Int64(Int(token))))
        var n = shape_size(dims)
        var data = List[Float64](capacity=n)
        for i in range(n):
            data.append(pattern[i % len(pattern)])
        var y = Noun.from_owned_float64(data^).with_shape(dims)
        print(result[True](y, axis, keep), result[False](y, axis, keep), sep="|")
