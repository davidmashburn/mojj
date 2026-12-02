"""Read pairs of Float64 bit-pattern vectors for the live differential."""

from std.collections import List
from std.memory import bitcast

from mojj import Noun
from mojj.numpy_signal import NumpySignalMode, numpy_convolve, numpy_correlate, _signal


def noun(row: String) raises -> Noun:
    var data = List[Float64]()
    for atom in row.split(" "):
        data.append(bitcast[DType.float64](Int64(Int(atom))))
    return Noun.from_owned_float64(data^)


def show(result: Noun):
    var bits = List[String]()
    for value in result.float_values:
        bits.append(String(bitcast[DType.uint64](value)))
    print(" ".join(bits))


def main() raises:
    comptime MISSING_LIBRARY = "/missing-mojj-signal-library"
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    for row in source.strip().split("\n"):
        var pair = row.split("|")
        var a = noun(String(pair[0]))
        var v = noun(String(pair[1]))
        for mode in [NumpySignalMode.FULL, NumpySignalMode.SAME, NumpySignalMode.VALID]:
            show(numpy_convolve(a, v, mode))
            show(numpy_correlate(a, v, mode))
            show(_signal[True](a, v, mode, MISSING_LIBRARY))
            show(_signal[False](a, v, mode, MISSING_LIBRARY))
