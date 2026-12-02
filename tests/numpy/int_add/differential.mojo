"""Evaluate all three public Int64 broadcast dyads in one process."""

from std.collections import List

from mojj import Noun, numpy_add, numpy_multiply, numpy_subtract


def ints(field: StringSlice) raises -> List[Int]:
    var result = List[Int]()
    if field.byte_length():
        for token in field.split(" "):
            result.append(Int(token))
    return result^


def encode(values: List[Int]) -> String:
    var parts = List[String]()
    for value in values:
        parts.append(String(value))
    return " ".join(parts)


def emit(value: Noun) raises:
    if not value.is_int():
        raise Error("expected Int64 result")
    print(encode(value.dims()), String(value.as_int()) if value.is_scalar() else encode(value.int_values), sep="|")


def main() raises:
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    for line in source.splitlines():
        var parts = line.split("|")
        var x = Noun(ints(parts[1])).with_shape(ints(parts[0]))
        var y = Noun(ints(parts[3])).with_shape(ints(parts[2]))
        try:
            emit(numpy_add(x, y))
        except:
            print("error")
        try:
            emit(numpy_subtract(x, y))
        except:
            print("error")
        try:
            emit(numpy_multiply(x, y))
        except:
            print("error")
