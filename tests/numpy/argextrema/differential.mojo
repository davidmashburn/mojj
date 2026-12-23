"""Read C-order samples and emit exact Int64 outputs from both arg reductions."""

from std.memory import bitcast
from mojj.nouns import Noun
from mojj.numpy_argextrema import numpy_argmax, numpy_argmin


def numbers(field: StringSlice) raises -> List[Int]:
    var values = List[Int]()
    for word in field.split():
        values.append(Int(word))
    return values^


def field(values: List[Int]) -> String:
    var words = List[String]()
    for value in values:
        words.append(String(value))
    return " ".join(words)


def run[minimum: Bool](y: Noun, axis: Optional[Int], keep: Bool) raises -> String:
    try:
        var out: Noun
        comptime if minimum:
            out = numpy_argmin(y, axis, keepdims=keep)
        else:
            out = numpy_argmax(y, axis, keepdims=keep)
        if not out.is_int():
            raise Error("wrong result dtype")
        var indices = String(out.int_value) if out.is_scalar() else field(out.int_values)
        return "ok|" + field(out.dims()) + "|" + indices
    except err:
        return String(err)


def main() raises:
    var records: String
    with open("/dev/stdin", "r") as source:
        records = source.read()
    for line in records.splitlines():
        var fields = line.split("|")
        var words = numbers(fields[4])
        var y: Noun
        if fields[0] == "b":
            var bits = List[Bool](capacity=len(words))
            for word in words:
                bits.append(Bool(word))
            y = Noun(bits)
        elif fields[0] == "i":
            y = Noun(words)
        else:
            var samples = List[Float64](capacity=len(words))
            for word in words:
                samples.append(bitcast[DType.float64](Int64(word)))
            y = Noun.from_owned_float64(samples^)
        y.set_shape(numbers(fields[1]))
        var axis: Optional[Int] = None
        if String(fields[2]) != "*":
            axis = Int(fields[2])
        var keep = fields[3] == "1"
        print(run[True](y, axis, keep))
        print(run[False](y, axis, keep))
