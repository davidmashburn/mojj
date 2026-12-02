from std.collections import List
from std.math import isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_true
from mojj import Noun


@no_inline
def noun(bits: List[UInt64], dims: List[Int]) raises -> Noun:
    var values = List[Float64](capacity=len(bits))
    for pattern in bits:
        values.append(bitcast[DType.float64](pattern))
    return Noun(values^).with_shape(dims)


@no_inline
def check(name: String, result: Noun, expected: Noun) raises:
    assert_true(result.is_float64(), name)
    assert_equal(result.dims(), expected.dims(), name)
    assert_equal(result.length(), expected.length(), name)
    for i in range(expected.length()):
        var want = expected.float_values[i]
        var got = result.float_values[i]
        if isnan(want):
            assert_true(isnan(got), name)
        else:
            assert_equal(bitcast[DType.uint64](got), bitcast[DType.uint64](want), name)
