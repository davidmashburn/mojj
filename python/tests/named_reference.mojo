"""Inputs for the inventory-driven compiled reference."""
from mojj import Noun
from std.math import inf
from std.memory import bitcast
from prepared_reference import monad, dyad


def unary_cases[phrase: StringLiteral]() raises:
    var vector = Noun(List[Float64]([0.125, 0.25, 0.5, 1.]))
    var matrix = vector.with_shape([2, 2])
    comptime needs_matrix = phrase == "numpy.fliplr" or phrase == "diagonal"
    comptime if not needs_matrix:
        monad[phrase](vector)
    comptime if phrase != "numpy.gradient":
        monad[phrase](matrix)
        monad[phrase](Noun(List[Float64]()).with_shape([2, 0]))
    var special = Noun(List[Float64]([
        -0., 0., -inf[DType.float64](), inf[DType.float64](),
        bitcast[DType.float64](UInt64(0xfff8000000000042)), 5.e-324,
    ]))
    comptime if needs_matrix:
        monad[phrase](special.with_shape([2, 3]))
    else:
        monad[phrase](special)


def binary_cases[phrase: StringLiteral]() raises:
    var a = Noun(List[Float64]([0.125, 0.25, 0.5, 2.]))
    var b = Noun(List[Float64]([2., 0.5, 1., 0.25]))
    comptime if phrase == "numpy.take" or phrase == "numpy.take_along_axis":
        dyad[phrase](a, Noun(List[Int]([-1, 0, 1])))
        dyad[phrase](a, Noun(List[Int]([4])))
    elif phrase == "matmul" or phrase == "solve":
        dyad[phrase](a.with_shape([2, 2]), b.with_shape([2, 2]))
    else:
        dyad[phrase](a, b)
        var special = Noun(List[Float64]([
            -0., inf[DType.float64](), -1., bitcast[DType.float64](UInt64(0x7ff8000000001234)),
        ]))
        dyad[phrase](a, special)


def extra_cases() raises:
    var matrix = Noun(List[Float64]([1., 2., 3., 4., 5., 6.])).with_shape([2, 3])
    monad["numpy.negative"](Noun(-0.))
    monad["numpy.count_nonzero"](Noun(2.))
    monad["numpy.isfinite"](Noun(inf[DType.float64]()))
    monad["numpy.sum axis 0"](matrix)
    monad["numpy.sum axis _1"](matrix)
    monad["numpy.sum axis 2"](matrix)
    monad["numpy.sum of scipy.special.entr"](matrix)
    monad["numpy.mean of numpy.square"](matrix)
    monad["numpy.mean axis _1 of numpy.square"](matrix)
    monad["numpy.all axis _1 of numpy.isfinite"](matrix)
    dyad["numpy.add"](matrix, Noun(List[Float64]([2., -3., 4.])))
    dyad["numpy.take_along_axis axis 0"](matrix, Noun(List[Int]([1, 0, 1])).with_shape([1, 3]))
