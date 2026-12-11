"""Measure the Mojo runtime allocation calls made by one native evaluation."""
from std.ffi import external_call
from std.memory import bitcast
from std.testing import assert_equal, assert_true

from mojj import Noun
from replay import evaluate


def count[phrase: StringLiteral, compiled: Bool](
    y: Noun, scenario: String,
) raises -> UInt64:
    var warm = evaluate[phrase, compiled](y)
    var calls: UInt64 = 0
    var nbytes: UInt64 = 0
    external_call["start_measuring", NoneType]()
    var result = evaluate[phrase, compiled](y)
    external_call["stop_measuring", NoneType](Pointer(to=calls), Pointer(to=nbytes))
    assert_equal(bitcast[DType.uint64](result), bitcast[DType.uint64](warm))
    print(phrase, y.length(), y.rank, scenario, compiled, calls, nbytes, sep=",")
    return nbytes


def compare[phrase: StringLiteral](y: Noun, scenario: String, replayed: Bool) raises:
    var eager = count[phrase, False](y, scenario)
    var fused = count[phrase, True](y, scenario)
    if replayed:
        assert_equal(eager, fused)
    else:
        assert_equal(fused, UInt64(0))
        assert_true(eager >= UInt64(8 * y.length()))


def both[scenario: StringLiteral, replayed: Bool = False](y: Noun) raises:
    compare["numpy.sum of numpy.absolute"](y, String(scenario), replayed)
    compare["numpy.mean of numpy.absolute"](y, String(scenario), replayed)


def main() raises:
    print("phrase,n,rank,scenario,fused,allocations,bytes")
    for n in [17, 65536]:
        var y = Noun.from_owned_float64(List[Float64](length=n, fill=1.000001))
        if n == 65536:
            y = y.with_shape([8, 32, 256])
        var missing = bitcast[DType.float64](UInt64(0x7ff8000000001234))
        both["finite"](y)
        y.float_values[n - 1] = missing
        both["one_nan"](y)
        y.float_values[1] = missing
        both["equal_nans"](y)
        y.float_values[1] = bitcast[DType.float64](UInt64(0x7ff8000000009876))
        both["distinct_nans", True](y)
