"""Reduce typed inputs and emit the exact three result types, shapes and values."""

from std.collections import List
from std.memory import bitcast

from mojj.nouns import Noun
from mojj.numpy_truth import numpy_all, numpy_any, numpy_count_nonzero


def integers(field: StringSlice) raises -> List[Int]:
    var words = List[Int]()
    for token in field.split():
        words.append(Int(token))
    return words^


def output(y: Noun) -> String:
    var dtype = "i" if y.is_int() else "b"
    var dims = List[String]()
    for n in y.dims():
        dims.append(String(n))
    var values = List[String]()
    if y.is_scalar():
        values.append(String(y.int_value if y.is_int() else Int(y.bool_value)))
    elif y.is_int():
        for x in y.int_values:
            values.append(String(x))
    else:
        for x in y.bool_values:
            values.append(String(Int(x)))
    return dtype + "|" + " ".join(dims) + "|" + " ".join(values)


def main() raises:
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    for line in source.splitlines():
        var f = line.split("|")
        var words = integers(f[2])
        var a: Noun
        if f[0] == "f":
            var values = List[Float64](capacity=len(words))
            for word in words:
                values.append(bitcast[DType.float64](Int64(word)))
            a = Noun.from_owned_float64(values^)
        elif f[0] == "b":
            var values = List[Bool](capacity=len(words))
            for word in words:
                values.append(word != 0)
            a = Noun(values)
        else:
            a = Noun(words)
        a.set_shape(integers(f[1]))
        var axis: Optional[Int] = None
        if String(f[3]) != "*":
            axis = Int(f[3])
        var keep = f[4] == "1"
        var results = List[String]()
        try:
            results.append(output(numpy_count_nonzero(a, axis, keepdims=keep)))
        except err:
            results.append("error|" + String(err))
        try:
            results.append(output(numpy_any(a, axis, keepdims=keep)))
        except err:
            results.append("error|" + String(err))
        try:
            results.append(output(numpy_all(a, axis, keepdims=keep)))
        except err:
            results.append("error|" + String(err))
        print(";".join(results))
