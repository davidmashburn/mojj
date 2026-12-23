"""Read one shaped Int64 noun and check scans, differences and reductions by axis."""

from std.collections import List

from mojj import Noun, numpy_cumprod, numpy_cumsum, numpy_diff, numpy_sum, numpy_prod, numpy_nansum, numpy_nanprod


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


def emit(value: Noun, *, allow_scalar: Bool = False) raises:
    if allow_scalar and value.is_scalar():
        print("|", value.as_int(), sep="")
        return
    if not value.is_int() or value.is_scalar():
        raise Error("expected an Int64 array")
    print(field(value.dims()), field(value.int_values), sep="|")


def main() raises:
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    for line in source.splitlines():
        var parts = line.split("|")
        var values = parse(parts[1])
        var dims = parse(parts[0])
        var x = Noun(values).with_shape(dims)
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
        var flags = List[Bool]()
        for value in values:
            flags.append(value < 0)
        var mask = Noun(flags).with_shape(dims)
        try:
            var delta = numpy_diff(mask) if axis == 99 else numpy_diff(mask, axis)
            if not delta.is_bool() or delta.is_scalar():
                print("unexpected diff result dtype or rank")
            else:
                var bits = List[Int]()
                for value in delta.bool_values:
                    bits.append(Int(value))
                print(field(delta.dims()), field(bits), sep="|")
        except:
            print("error")
        var selected = Optional[Int]()
        if axis != 99:
            selected = axis
        try:
            emit(numpy_cumsum(mask) if axis == 99 else numpy_cumsum(mask, axis))
        except:
            print("error")
        try:
            emit(numpy_cumprod(mask) if axis == 99 else numpy_cumprod(mask, axis))
        except:
            print("error")
        for keep in range(2):
            reductions(x, selected, Bool(keep))
            reductions(mask, selected, Bool(keep))


def reductions(y: Noun, selected: Optional[Int], keep: Bool) raises:
    try:
        emit(numpy_sum(y, selected, keepdims=keep), allow_scalar=True)
    except:
        print("error")
    try:
        emit(numpy_prod(y, selected, keepdims=keep), allow_scalar=True)
    except:
        print("error")
    try:
        emit(numpy_nansum(y, selected, keepdims=keep), allow_scalar=True)
    except:
        print("error")
    try:
        emit(numpy_nanprod(y, selected, keepdims=keep), allow_scalar=True)
    except:
        print("error")
