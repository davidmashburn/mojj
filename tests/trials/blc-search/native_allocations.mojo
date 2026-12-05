"""Warm single-call KGEN allocation counts; link the existing macOS interposer."""
from std.ffi import external_call
from mojj import Noun

from native import (
    REVERSE_TWICE, IDENTITY, SQUARE_TWICE, SQUARE_EXPLICIT,
    check_input, evaluate, make_input, same,
)


def measure[source: StringLiteral](x: Noun, pair: String, arm: String, replicate: Int) raises:
    var expected = evaluate[source](x)
    var calls: UInt64 = 0
    var size: UInt64 = 0
    external_call["start_measuring", NoneType]()
    var result = evaluate[source](x)
    external_call["stop_measuring", NoneType](Pointer(to=calls), Pointer(to=size))
    same(result, expected)
    print(pair, x.length(), arm, replicate, calls, size, sep=",")


def main() raises:
    print("pair,n,arm,replicate,calls,requested_bytes")
    for n in [0, 1, 16, 8192]:
        for replicate in range(3):
            var x = make_input(n, replicate)
            check_input(x)
            measure[REVERSE_TWICE](x, "reverse", "twice", replicate)
            measure[IDENTITY](x, "reverse", "identity", replicate)
            measure[SQUARE_TWICE](x, "square", "twice", replicate)
            measure[SQUARE_EXPLICIT](x, "square", "explicit", replicate)
