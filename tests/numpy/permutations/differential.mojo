"""Run deterministic axis operations on typed integer bit patterns."""

from std.memory import bitcast
from mojj import Noun, numpy_moveaxis, numpy_swapaxes, numpy_transpose


def integers(text: StringSlice) raises -> List[Int]:
    var data = List[Int]()
    for word in text.split():
        data.append(Int(word))
    return data^


def permute(op: StringSlice, y: Noun, a: List[Int], b: List[Int]) raises -> Noun:
    if op == "reverse":
        return numpy_transpose(y)
    if op == "transpose":
        return numpy_transpose(y, a)
    if op == "swap":
        return numpy_swapaxes(y, a[0], b[0])
    if op == "move":
        return numpy_moveaxis(y, a, b)
    raise Error("unknown fixture operation")


def row(source: StringSlice) raises -> String:
    var fields = source.split("|")
    var dims = integers(fields[2])
    var words = integers(fields[3])
    var noun: Noun
    if fields[1] == "float":
        var data = List[Float64](capacity=len(words))
        for word in words:
            data.append(bitcast[DType.float64](Int64(word)))
        noun = Noun.from_owned_float64(data^)
    elif fields[1] == "bool":
        var data = List[Bool](capacity=len(words))
        for word in words:
            data.append(word != 0)
        noun = Noun(data)
    else:
        noun = Noun(words)
    noun.set_shape(dims)
    var result = permute(fields[0], noun, integers(fields[4]), integers(fields[5]))
    var shape = List[String]()
    var bits = List[String]()
    for extent in result.dims():
        shape.append(String(extent))
    for i in range(result.length()):
        if result.is_float64():
            var value = result.float_value if result.is_scalar() else result.float_values[i]
            bits.append(String(bitcast[DType.int64](value)))
        elif result.is_bool():
            var value = result.bool_value if result.is_scalar() else result.bool_values[i]
            bits.append(String(Int(value)))
        else:
            bits.append(String(result.int_value if result.is_scalar() else result.int_values[i]))
    var dtype = "float" if result.is_float64() else ("bool" if result.is_bool() else "int")
    return dtype + "|" + " ".join(shape) + "|" + " ".join(bits)


def main() raises:
    var lines: String
    with open("/dev/stdin", "r") as stream:
        lines = stream.read()
    for line in lines.splitlines():
        try:
            print(row(line))
        except:
            print("error")
