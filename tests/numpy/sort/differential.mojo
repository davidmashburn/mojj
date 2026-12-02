"""Run stable sorting fixtures encoded as signed integer bit patterns."""

from std.memory import bitcast
from mojj import Noun
from mojj.numpy_sort import numpy_sort, numpy_argsort


def integers(text: StringSlice) raises -> List[Int]:
    var data = List[Int]()
    for word in text.split():
        data.append(Int(word))
    return data^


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
    var axis = Optional[Int](None)
    if not (fields[4] == "flat"):
        axis = Int(fields[4])
    var result = numpy_argsort(noun, axis) if fields[0] == "argsort" else numpy_sort(noun, axis)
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
