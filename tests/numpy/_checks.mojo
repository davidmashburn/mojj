"""Assertions shared by the generated, Python-free NumPy fixture replay."""

from std.collections import List
from std.math import isinf, isnan
from std.memory import bitcast
from std.testing import assert_true

from mojj import Noun
from mojj.nouns import NounDType


def noun(bits: List[UInt64], dims: List[Int]) raises -> Noun:
    var values = List[Float64](capacity=len(bits))
    for pattern in bits:
        values.append(bitcast[DType.float64](pattern))
    return Noun(values^).with_shape(dims)


def check(
    name: String,
    actual: Noun,
    expected: Noun,
    absolute_bounds: List[Float64],
) raises:
    assert_true(actual.dtype == NounDType.FLOAT64, name + ": dtype")
    assert_true(actual.rank == expected.rank, name + ": rank")
    assert_true(actual.dims() == expected.dims(), name + ": shape")
    assert_true(actual.length() == expected.length(), name + ": length")
    assert_true(len(absolute_bounds) == expected.length(), name + ": bounds")
    for index in range(expected.length()):
        var got = actual.float_value if actual.is_scalar() else actual.float_values[index]
        var want = expected.float_value if expected.is_scalar() else expected.float_values[index]
        var context = name + ": value " + String(index)
        if isnan(want):
            assert_true(isnan(got), context + " must be NaN")
        elif isinf(want) or absolute_bounds[index] == 0.0:
            assert_true(
                bitcast[DType.uint64](got) == bitcast[DType.uint64](want),
                context + " must match bits",
            )
        else:
            assert_true(
                abs(got - want) <= absolute_bounds[index],
                context + " exceeds reduction bound",
            )
            if got == 0.0 and want == 0.0:
                assert_true(
                    bitcast[DType.uint64](got) == bitcast[DType.uint64](want),
                    context + " must match zero sign",
                )
