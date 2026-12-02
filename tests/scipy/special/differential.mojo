"""Read binary64 words and emit each scalar kernel result as bits."""

from std.memory import bitcast
from mojj.scipy_special import Erf, Erfc, LogExpit, Ndtr


def main() raises:
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    for pattern in source.split():
        var x = bitcast[DType.float64](Int64(Int(pattern)))
        print(
            bitcast[DType.uint64](LogExpit.apply(x)),
            bitcast[DType.uint64](Erf.apply(x)),
            bitcast[DType.uint64](Erfc.apply(x)),
            bitcast[DType.uint64](Ndtr.apply(x)),
        )
