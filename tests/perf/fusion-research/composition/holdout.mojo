from std.memory import bitcast
from std.testing import assert_equal
from mojj import Noun, numpy_diff
from probe import collect, Delta, Signal


def check(x: Noun) raises:
    var expected = numpy_diff(numpy_diff(x))
    var actual = collect[Delta[Delta[Signal]]](x, Noun(0.0), max(0, x.length() - 2))
    assert_equal(expected.dims(), actual.dims())
    assert_equal(expected.dtype == actual.dtype, True)
    for i in range(expected.length()):
        assert_equal(bitcast[DType.uint64](actual.float_values[i]),
                     bitcast[DType.uint64](expected.float_values[i]))


def main() raises:
    for n in [0, 1, 2, 3, 31, 128, 257]:
        var data = List[Float64](capacity=n)
        for i in range(n):
            data.append(Float64((i * 17) % 61 - 33) / 7.)
        check(Noun.from_owned_float64(data^))
    var nan = bitcast[DType.float64](UInt64(0x7ff8000000000005))
    check(Noun(List[Float64]([nan, -0., 0., 1.e16, 1., -1.e16, nan])))
    print("passed: eight second-difference fixtures with the unmodified producer and collector")
