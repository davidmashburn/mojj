"""Evaluate one encoded Float64 fixture per line."""
from std.memory import bitcast
from mojj import Noun
from mojj.scipy_simpson import scipy_integrate_simpson


def row(text: StringSlice) raises -> String:
    var fields = text.split("|")
    var dims = List[Int]()
    var samples = List[Float64]()
    for token in fields[0].split():
        dims.append(Int(token))
    for token in fields[3].split():
        samples.append(bitcast[DType.float64](Int64(Int(token))))
    var input = Noun.from_owned_float64(samples^)
    input.set_shape(dims)
    var output = scipy_integrate_simpson(input, axis=Int(fields[1]),
                                          dx=bitcast[DType.float64](Int64(Int(fields[2]))))
    var shape = List[String]()
    var words = List[String]()
    for extent in output.dims():
        shape.append(String(extent))
    for i in range(output.length()):
        var value = output.float_value if output.is_scalar() else output.float_values[i]
        words.append(String(bitcast[DType.int64](value)))
    return " ".join(shape) + "|" + " ".join(words)


def main() raises:
    var rows: String
    with open("/dev/stdin", "r") as stream:
        rows = stream.read()
    for text in rows.splitlines():
        try:
            print(row(text))
        except:
            print("error")
