"""Run join fixtures encoded as signed integer bit patterns."""

from std.memory import bitcast
from mojj import Noun
from mojj.numpy_join import numpy_concatenate, numpy_stack


def integers(text: StringSlice) raises -> List[Int]:
    var data = List[Int]()
    for word in text.split():
        data.append(Int(word))
    return data^


def operand(text: StringSlice) raises -> Noun:
    var fields = text.split("/")
    var dims = integers(fields[1])
    var words = integers(fields[2])
    var noun: Noun
    if fields[0] == "float":
        var data = List[Float64](capacity=len(words))
        for word in words:
            data.append(bitcast[DType.float64](Int64(word)))
        noun = Noun.from_owned_float64(data^)
    elif fields[0] == "bool":
        var data = List[Bool](capacity=len(words))
        for word in words:
            data.append(word != 0)
        noun = Noun(data)
    else:
        noun = Noun(words)
    noun.set_shape(dims)
    return noun^


def row(source: StringSlice) raises -> String:
    var fields = source.split("|")
    var inputs = List[Noun]()
    for j in range(2, len(fields)):
        inputs.append(operand(fields[j]))
    var axis = Optional[Int](None)
    if not (fields[1] == "flat"):
        axis = Int(fields[1])
    var result = numpy_stack(inputs, axis.value()) if fields[0] == "stack" else numpy_concatenate(inputs, axis)
    var shape = List[String]()
    var bits = List[String]()
    for extent in result.dims():
        shape.append(String(extent))
    for i in range(result.length()):
        if result.is_float64():
            var value = result.float_values[i]
            bits.append(String(bitcast[DType.int64](value)))
        elif result.is_bool():
            var value = result.bool_values[i]
            bits.append(String(Int(value)))
        else:
            bits.append(String(result.int_values[i]))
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
