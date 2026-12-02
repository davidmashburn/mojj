"""Read one shaped Int64 noun and compare scans and differences by axis."""

from std.collections import List

from mojj import Noun, numpy_cumprod, numpy_cumsum, numpy_diff


def parse(field: StringSlice) raises -> List[Int]:
    var result = List[Int]()
    if field.byte_length():
        for token in field.split(" "):
            result.append(Int(token))
    return result^


def field(values: List[Int]) -> String:
    var text = List[String]()
    for value in values:
        text.append(String(value))
    return " ".join(text)


def emit(value: Noun) raises:
    if not value.is_int() or value.is_scalar():
        raise Error("expected an Int64 array")
    print(field(value.dims()), field(value.int_values), sep="|")


def main() raises:
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    for line in source.splitlines():
        var parts = line.split("|")
        var x = Noun(parse(parts[1])).with_shape(parse(parts[0]))
        var axis = Int(parts[2])
        try:
            emit(numpy_cumsum(x) if axis == 99 else numpy_cumsum(x, axis))
        except:
            print("error")
        try:
            emit(numpy_cumprod(x) if axis == 99 else numpy_cumprod(x, axis))
        except:
            print("error")
        try:
            emit(numpy_diff(x) if axis == 99 else numpy_diff(x, axis))
        except:
            print("error")
