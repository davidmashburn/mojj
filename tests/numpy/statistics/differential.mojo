"""Evaluate typed statistics on bit patterns supplied by holdout.py."""

from std.collections import List
from std.memory import bitcast

from mojj import Noun
from mojj.numpy_statistics import numpy_std, numpy_var
from checks import repeated


def result_bits(y: Noun) -> String:
    var bits = List[String](capacity=y.length())
    if y.is_scalar():
        bits.append(String(bitcast[DType.uint64](y.float_value)))
    else:
        for value in y.float_values:
            bits.append(String(bitcast[DType.uint64](value)))
    return " ".join(bits)


def main() raises:
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    for line in source.splitlines():
        var fields = line.split("|")
        var dims = List[Int]()
        if fields[0].byte_length():
            for item in fields[0].split(" "):
                dims.append(Int(item))
        var pattern = List[UInt64]()
        if fields[4].byte_length():
            for atom in fields[4].split(" "):
                pattern.append(bitcast[DType.uint64](Int64(Int(atom))))
        var y = repeated(pattern, dims)
        var axis: Optional[Int] = None
        if String(fields[1]) != "*":
            axis = Int(fields[1])
        var d = Int(fields[2])
        var keep = String(fields[3]) == "1"
        var v = numpy_var(y, axis, ddof=d, keepdims=keep)
        var s = numpy_std(y, axis, ddof=d, keepdims=keep)
        var v_dims = List[String]()
        var s_dims = List[String]()
        for extent in v.dims():
            v_dims.append(String(extent))
        for extent in s.dims():
            s_dims.append(String(extent))
        print(" ".join(v_dims), result_bits(v), " ".join(s_dims), result_bits(s), sep="|")
