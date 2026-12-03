"""Evaluate both typed trapezoid names on C-order signed binary64 input bits."""

from std.memory import bitcast
import mojj as jj


def encoded(y: jj.Noun) -> String:
    var dims = List[String]()
    for extent in y.dims():
        dims.append(String(extent))
    var bits = List[String]()
    if y.is_scalar():
        bits.append(String(bitcast[DType.int64](y.float_value)))
    else:
        for value in y.float_values:
            bits.append(String(bitcast[DType.int64](value)))
    return " ".join(dims) + "|" + " ".join(bits)


def answer(line: StringSlice) raises -> String:
    var parts = line.split("|")
    var dims = List[Int]()
    for token in parts[0].split():
        dims.append(Int(token))
    var data = List[Float64]()
    for token in parts[1].split():
        data.append(bitcast[DType.float64](Int64(Int(token))))
    var y = jj.Noun.from_owned_float64(data^)
    y.set_shape(dims)
    var left: String
    var right: String
    if len(parts) > 4 and parts[3] == "x":
        var coordinates = List[Float64]()
        for token in parts[4].split():
            coordinates.append(bitcast[DType.float64](Int64(Int(token))))
        var x = jj.Noun.from_owned_float64(coordinates^)
        var axis = Int(parts[2])
        left = encoded(jj.numpy_trapezoid(y, axis, x=x))
        right = encoded(jj.scipy_integrate_trapezoid(y, axis, x=x))
    elif len(parts) > 3 and not (parts[3] == "*"):
        var dx = bitcast[DType.float64](Int64(Int(parts[3])))
        if parts[2] == "*":
            left = encoded(jj.numpy_trapezoid(y, dx=dx))
            right = encoded(jj.scipy_integrate_trapezoid(y, dx=dx))
        else:
            var axis = Int(parts[2])
            left = encoded(jj.numpy_trapezoid(y, axis, dx=dx))
            right = encoded(jj.scipy_integrate_trapezoid(y, axis, dx=dx))
    elif parts[2] == "*":
        left = encoded(jj.numpy_trapezoid(y))
        right = encoded(jj.scipy_integrate_trapezoid(y))
    else:
        var axis = Int(parts[2])
        left = encoded(jj.numpy_trapezoid(y, axis))
        right = encoded(jj.scipy_integrate_trapezoid(y, axis))
    return left + "|" + right


def main() raises:
    var rows: String
    with open("/dev/stdin", "r") as stream:
        rows = stream.read()
    for row in rows.splitlines():
        try:
            print(answer(row))
        except:
            print("error")
