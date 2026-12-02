"""Evaluate shape-preserving classifications and three-input selection by exact bits."""

from std.collections import List
from std.memory import bitcast

from mojj.nouns import Noun
from mojj.numpy_predicates import numpy_isfinite, numpy_isinf, numpy_isnan, numpy_signbit
from mojj.numpy_where import numpy_where


def numbers(field: StringSlice) raises -> List[Int]:
    var out = List[Int]()
    for token in field.split():
        out.append(Int(token))
    return out^


def noun(dtype: StringSlice, shape: StringSlice, data: StringSlice) raises -> Noun:
    var out: Noun
    var words = numbers(data)
    if dtype == "f":
        var values = List[Float64](capacity=len(words))
        for word in words:
            values.append(bitcast[DType.float64](Int64(word)))
        out = Noun.from_owned_float64(values^)
    elif dtype == "b":
        var values = List[Bool](capacity=len(words))
        for word in words:
            values.append(word != 0)
        out = Noun(values)
    else:
        out = Noun(words)
    out.set_shape(numbers(shape))
    return out^


def output(y: Noun) -> String:
    var dims = List[String]()
    for dim in y.dims():
        dims.append(String(dim))
    var values = List[String]()
    var dtype = "b"
    if y.is_bool():
        if y.is_scalar():
            values.append(String(Int(y.bool_value)))
        else:
            for value in y.bool_values:
                values.append(String(Int(value)))
    elif y.is_float64():
        dtype = "f"
        if y.is_scalar():
            values.append(String(bitcast[DType.int64](y.float_value)))
        else:
            for value in y.float_values:
                values.append(String(bitcast[DType.int64](value)))
    else:
        dtype = "i"
        if y.is_scalar():
            values.append(String(y.int_value))
        else:
            for value in y.int_values:
                values.append(String(value))
    return dtype + "|" + " ".join(dims) + "|" + " ".join(values)


def main() raises:
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    for line in source.splitlines():
        var f = line.split("|")
        if f[0] == "p":
            var a = noun(f[1], f[2], f[3])
            print(output(numpy_isfinite(a)), output(numpy_isinf(a)), output(numpy_isnan(a)), output(numpy_signbit(a)), sep=";")
        else:
            var c = noun("b", f[1], f[2])
            var x = noun(f[3], f[4], f[5])
            var y = noun(f[3], f[6], f[7])
            try:
                print(output(numpy_where(c, x, y)))
            except err:
                print("error|", err, sep="")
