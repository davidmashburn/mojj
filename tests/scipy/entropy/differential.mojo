"""Read pairs of signed binary64 bit patterns and return each operation's result bits."""

from std.memory import bitcast

from mojj.nouns import Noun
from mojj.scipy_entropy import scipy_special_entr, scipy_special_rel_entr, scipy_special_xlog1py, scipy_special_xlogy


def main() raises:
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    for line in source.splitlines():
        var fields = line.split(" ")
        var x = Noun(bitcast[DType.float64](Int64(Int(fields[0]))))
        var y = Noun(bitcast[DType.float64](Int64(Int(fields[1]))))
        print(
            bitcast[DType.int64](scipy_special_entr(x).float_value),
            bitcast[DType.int64](scipy_special_rel_entr(x, y).float_value),
            bitcast[DType.int64](scipy_special_xlogy(x, y).float_value),
            bitcast[DType.int64](scipy_special_xlog1py(x, y).float_value),
        )
