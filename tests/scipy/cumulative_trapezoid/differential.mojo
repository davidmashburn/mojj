"""Read signed Float64 bit patterns and return C-order shape and result bits."""

from std.memory import bitcast
from mojj.nouns import Noun
from mojj.scipy_cumulative_trapezoid import scipy_integrate_cumulative_trapezoid


def number(token: StringSlice) raises -> Float64:
    return bitcast[DType.float64](Int64(Int(token)))


def floats(field: StringSlice) raises -> List[Float64]:
    var result = List[Float64]()
    for token in field.split():
        result.append(number(token))
    return result^


def answer(line: StringSlice) raises -> String:
    var parts = line.split("|")
    var dims = List[Int]()
    for token in parts[0].split():
        dims.append(Int(token))
    var y = Noun.from_owned_float64(floats(parts[1]))
    y.set_shape(dims)
    var axis = Int(parts[2])
    var initial: Optional[Float64] = None
    if String(parts[3]) != "*":
        initial = number(parts[3])
    var output: Noun
    if parts[4] == "x":
        output = scipy_integrate_cumulative_trapezoid(y, Noun.from_owned_float64(floats(parts[5])),
                                                      axis=axis, initial=initial)
    else:
        output = scipy_integrate_cumulative_trapezoid(y, dx=number(parts[5]), axis=axis, initial=initial)
    var shape = List[String]()
    var bits = List[String]()
    for extent in output.dims():
        shape.append(String(extent))
    for value in output.float_values:
        bits.append(String(bitcast[DType.int64](value)))
    return " ".join(shape) + "|" + " ".join(bits)


def main() raises:
    var rows: String
    with open("/dev/stdin", "r") as stream:
        rows = stream.read()
    for row in rows.splitlines():
        try:
            print(answer(row))
        except:
            print("error")
