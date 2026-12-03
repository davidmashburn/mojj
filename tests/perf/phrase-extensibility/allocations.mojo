"""Measure one warmed evaluation on a prepared, owned Float64 vector."""
from std.ffi import external_call
from std.memory import bitcast
from std.testing import assert_equal, assert_true
from mojj import Noun
from trial import AREA, VARIATION, EXPR, DIRECT, evaluate


def measure[phrase: Int, method: Int](x: Noun) raises:
    var expected = evaluate[phrase, DIRECT](x)
    var warm = evaluate[phrase, method](x)
    assert_equal(bitcast[DType.uint64](expected.float_value), bitcast[DType.uint64](warm.float_value))
    for replicate in range(3):
        var calls: UInt64 = 0
        var size: UInt64 = 0
        external_call["start_measuring", NoneType]()
        var result = evaluate[phrase, method](x)
        external_call["stop_measuring", NoneType](Pointer(to=calls), Pointer(to=size))
        assert_true(result.is_scalar() and result.is_float64())
        assert_equal(bitcast[DType.uint64](result.float_value), bitcast[DType.uint64](expected.float_value))
        print(phrase, x.length(), method, replicate + 1, calls, size, result.float_value, sep=",")


def main() raises:
    print("phrase,n,method,replicate,calls,requested_bytes,result")
    for n in [16, 65536]:
        var values = List[Float64](length=n, fill=0.0)
        for i in range(n):
            values[i] = Float64((i * 37) % 1024 - 512) / 16.0
        var x = Noun.from_owned_float64(values^)
        measure[AREA, EXPR](x)
        measure[AREA, DIRECT](x)
        measure[VARIATION, EXPR](x)
        measure[VARIATION, DIRECT](x)
