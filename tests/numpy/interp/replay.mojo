"""Python-free checks for real, nonperiodic interpolation."""

from std.collections import List
from std.math import inf, nan
from std.memory import bitcast
from std.testing import assert_raises, assert_true

from mojj.nouns import Noun
from mojj import numpy_interp
from _checks import check


def vector(var values: List[Float64]) -> Noun:
    return Noun.from_owned_float64(values^)


def exact(name: String, result: Noun, expected: Noun) raises:
    check(name, result, expected, List[Float64](length=expected.length(), fill=0.))


def main() raises:
    # A dyadic affine function has exactly representable values throughout.
    var xp = vector([-1., 1., 5.])
    var fp = vector([-5., 1., 13.])  # f(x) = 3*x - 2
    var x = vector([3., -0.5, 0.75, -4., 6., 1.]).with_shape([1, 2, 3])
    exact("affine tensor", numpy_interp(x, xp, fp),
          vector([7., -3.5, 0.25, -5., 13., 1.]).with_shape([1, 2, 3]))
    exact("scalar", numpy_interp(Noun(0.5), xp, fp), Noun(-0.5))
    var empty = vector([]).with_shape([2, 0, 4])
    exact("empty shape", numpy_interp(empty, xp, fp), empty)

    var missing = nan[DType.float64]()
    var infinity = inf[DType.float64]()
    var repeated = vector([-0., 0., 1., 1., 2., 2.])
    var records = vector([-2., 4., 8., 0., 2., -0.])
    exact("duplicate knots", numpy_interp(vector([-1., -0., 0.5, 1., 1.5, 2., 3.]),
                                          repeated, records, -0., -infinity),
          vector([-0., 4., 6., 0., 1., -0., -infinity]))
    exact("all equal", numpy_interp(vector([-1., 0., 1.]), vector([0., -0., 0.]),
                                    vector([1., 2., 3.])), vector([1., 3., 3.]))
    exact("single knot", numpy_interp(vector([-infinity, 0., infinity, missing]),
                                      vector([0.]), vector([4.]), left=-1., right=1.),
          vector([-1., 4., 1., 4.]))
    exact("retry from right", numpy_interp(Noun(1.), vector([-infinity, 2.]), vector([1., 7.])),
          Noun(7.))
    exact("equal endpoint fallback", numpy_interp(Noun(0.), vector([-infinity, infinity]),
                                                   vector([-0., 0.])), Noun(-0.))
    exact("two infinite endpoints", numpy_interp(Noun(1.), vector([0., 2.]),
                                                  vector([infinity, infinity])), Noun(infinity))
    exact("overflowing slope", numpy_interp(vector([0., 0.5, 1.]), vector([0., 1.]),
                                            vector([-1.6e308, 1.6e308])),
          vector([-1.6e308, infinity, 1.6e308]))
    # Mac arm64 NumPy rounds the slope 6/5, then performs a fused multiply-add.
    exact("fused segment", numpy_interp(Noun(3.), vector([0., 5.]), vector([-5., 1.])),
          Noun(bitcast[DType.float64](UInt64(0xbff6666666666667))))

    # Copies preserve a signaling payload at exact knots, NaN queries and fills.
    var payload = UInt64(0x7ff0123456789abc)
    var snan = bitcast[DType.float64](payload)
    var copied = numpy_interp(vector([0., snan, -1.]), vector([0., 1.]),
                              vector([snan, 1.]), left=snan)
    for value in copied.float_values:
        assert_true(bitcast[DType.uint64](value) == payload)

    with assert_raises(contains="one-dimensional knot vectors"):
        _ = numpy_interp(x, xp, Noun(1.))
    with assert_raises(contains="one-dimensional knot vectors"):
        _ = numpy_interp(x, xp.with_shape([3, 1]), fp)
    with assert_raises(contains="nonempty knot vectors of equal length"):
        _ = numpy_interp(empty, vector([]), vector([]))
    with assert_raises(contains="nonempty knot vectors of equal length"):
        _ = numpy_interp(x, xp, vector([4.]))
    for invalid in [vector([missing]), vector([0., missing]), vector([2., 0.])]:
        with assert_raises(contains="nondecreasing coordinates without NaNs"):
            _ = numpy_interp(x, invalid, invalid)
    with assert_raises(contains="require Float64"):
        _ = numpy_interp(Noun(2), xp, fp)
    with assert_raises(contains="require Float64"):
        _ = numpy_interp(x, Noun(List[Int]([1, 2, 3])), fp)
    with assert_raises(contains="require Float64"):
        _ = numpy_interp(x, xp, Noun(List[Bool]([True, True, False])))
    fp._dimensions = [3]
    with assert_raises(contains="malformed"):
        _ = numpy_interp(x, xp, fp)
