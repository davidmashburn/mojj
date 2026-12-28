"""Compare bounded spatial-distance phrases directly with the typed API.

Run with --fp-mode contract=off. See spatial.md for the comparison domains.
"""

from std.collections import List
from std.math import isfinite, isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

import mojj as jj


comptime CITYBLOCK = "numpy.sum of numpy.absolute of minus"
comptime BRAYCURTIS = "(numpy.sum of numpy.absolute of minus) divide (numpy.sum of numpy.absolute of plus)"
comptime CANBERRA = "numpy.nansum of ((numpy.absolute of minus) divide (plus bind numpy.absolute))"
comptime EUCLIDEAN = "sqrt of numpy.sum of square of minus"
comptime CHEBYSHEV = "numpy.max of numpy.absolute of minus"


def _exact(actual: jj.Noun, expected: Float64, label: String) raises:
    assert_true(actual.is_float64(), label)
    assert_true(actual.is_scalar(), label)
    assert_equal(actual.dims(), List[Int](), label)
    assert_equal(
        bitcast[DType.uint64](actual.float_value),
        bitcast[DType.uint64](expected),
        label,
    )


def _pair[
    phrase: StringLiteral,
    metric: def(List[Float64], List[Float64]) raises thin -> Float64,
](label: String, u: List[Float64], v: List[Float64]) raises:
    var expected = metric(u, v)
    var left = jj.Noun(u)
    var right = jj.Noun(v)
    _exact(jj.Expr[phrase].dyad(left, right), expected, label)
    _exact(
        jj.Expr[phrase, optimize=False].dyad(left, right),
        expected,
        label + " recursive",
    )


def _finite_pair(label: String, u: List[Float64], v: List[Float64]) raises:
    assert_equal(len(u), len(v), label)
    var finite_differences = True
    for i in range(len(u)):
        assert_true(isfinite(u[i]) and isfinite(v[i]), label)
        if not isfinite(u[i] - v[i]):
            finite_differences = False
    _pair[CITYBLOCK, jj.scipy_spatial_distance_cityblock](label + " cityblock", u, v)
    _pair[BRAYCURTIS, jj.scipy_spatial_distance_braycurtis](label + " Bray-Curtis", u, v)
    _pair[CANBERRA, jj.scipy_spatial_distance_canberra](label + " Canberra", u, v)
    if finite_differences:
        _pair[EUCLIDEAN, jj.scipy_spatial_distance_euclidean](label + " Euclidean", u, v)
    if len(u) > 0:
        _pair[CHEBYSHEV, jj.scipy_spatial_distance_chebyshev](label + " Chebyshev", u, v)


def _finite_fixtures() raises:
    var tiny = bitcast[DType.float64](UInt64(1))
    var normal = bitcast[DType.float64](UInt64(0x0010000000000000))
    var largest = bitcast[DType.float64](UInt64(0x7fefffffffffffff))
    _finite_pair("empty", List[Float64](), List[Float64]())
    _finite_pair(
        "signed", List[Float64]([1.25, -2.5, 0.0, 8.0, 16.75]),
        List[Float64]([-0.5, -0.25, 0.0, 7.0, -20.5]),
    )
    _finite_pair("negative zero alone", [-0.0], [0.0])
    _finite_pair("signed zeros", [-0.0, 0.0], [0.0, -0.0])
    _finite_pair("zero Bray-Curtis denominator", [2.0, -5.0], [-2.0, 5.0])
    _finite_pair("subnormal", [tiny, -tiny, normal], [0.0, tiny, -normal])
    _finite_pair("squared overflow", [1.0e200], [0.0])
    _finite_pair("sum overflow", [1.0e154, -1.0e154], [0.0, 0.0])
    _finite_pair("difference overflow", [largest], [-largest])
    _finite_pair("denominator overflow", [largest, 1.0], [largest / 2.0, -2.0])
    _finite_pair("both totals overflow", [largest, largest], [0.0, 0.0])
    _finite_pair(
        "rounded squares",
        [bitcast[DType.float64](UInt64(0xc0073ecade304d48)),
         bitcast[DType.float64](UInt64(0xc02f1826a439f657))],
        [bitcast[DType.float64](UInt64(0x402f0e7d95bc609b)),
         bitcast[DType.float64](UInt64(0xc01378c13521cfb3))],
    )

    # Large and tiny terms expose grouping at both pairwise-sum boundaries.
    var u_pattern = List[Float64]([1.0e16, 1.0, -1.0e16, -0.0, normal, tiny, 3.0, -5.0])
    var v_pattern = List[Float64]([0.0, -1.0, 0.0, 0.0, -normal, 0.0, -3.0, 4.0])
    for count in [1, 2, 7, 8, 9, 127, 128, 129, 255, 256, 257]:
        for offset in range(4):
            var u = List[Float64](capacity=count)
            var v = List[Float64](capacity=count)
            for i in range(count):
                u.append(u_pattern[(i + offset) % len(u_pattern)])
                v.append(v_pattern[(i + offset) % len(v_pattern)])
            _finite_pair("pairwise " + String(count) + " offset " + String(offset), u, v)


def _canberra_nonfinites() raises:
    var infinity = bitcast[DType.float64](UInt64(0x7ff0000000000000))
    var nan = bitcast[DType.float64](UInt64(0x7ff8000000001234))
    _pair[CANBERRA, jj.scipy_spatial_distance_canberra](
        "Canberra replaces every NaN term", [0.0, infinity, infinity, nan, -nan, 3.0],
        [-0.0, infinity, -infinity, 1.0, nan, -1.0],
    )


def _length_error[
    metric: def(List[Float64], List[Float64]) raises thin -> Float64,
]() raises:
    with assert_raises(contains="spatial distance requires equal-length vectors"):
        _ = metric(List[Float64]([1.0, 2.0]), List[Float64]([0.0, 0.0, 0.0]))


def _domain_witnesses() raises:
    # Finite coordinates can already have an infinite difference. The typed
    # Euclidean entry point rejects it; the unguarded phrase returns infinity.
    var largest = bitcast[DType.float64](UInt64(0x7fefffffffffffff))
    var infinity = bitcast[DType.float64](UInt64(0x7ff0000000000000))
    var u = List[Float64]([largest])
    var v = List[Float64]([-largest])
    with assert_raises(contains="finite coordinate differences"):
        _ = jj.scipy_spatial_distance_euclidean(u, v)
    _exact(jj.Expr[EUCLIDEAN].dyad(jj.Noun(u), jj.Noun(v)), infinity, "Euclidean boundary")
    _exact(
        jj.Expr[EUCLIDEAN, optimize=False].dyad(jj.Noun(u), jj.Noun(v)),
        infinity, "Euclidean boundary recursive",
    )

    # Chebyshev keeps the first term and only replaces it with a greater one.
    # A later NaN is ignored there, whereas numpy.max propagates it.
    var nan = bitcast[DType.float64](UInt64(0x7ff8000000001234))
    u = [1.0, nan, 7.0]
    v = [0.0, 0.0, 0.0]
    assert_equal(bitcast[DType.uint64](jj.scipy_spatial_distance_chebyshev(u, v)),
                 bitcast[DType.uint64](Float64(7.0)))
    assert_true(isnan(jj.Expr[CHEBYSHEV].dyad(jj.Noun(u), jj.Noun(v)).float_value))
    assert_true(isnan(jj.Expr[CHEBYSHEV, optimize=False].dyad(jj.Noun(u), jj.Noun(v)).float_value))
    with assert_raises(contains="at least one coordinate"):
        _ = jj.scipy_spatial_distance_chebyshev(List[Float64](), List[Float64]())
    with assert_raises(contains="zero-size array"):
        _ = jj.Expr[CHEBYSHEV].dyad(jj.Noun(List[Float64]()), jj.Noun(List[Float64]()))
    with assert_raises(contains="zero-size array"):
        _ = jj.Expr[CHEBYSHEV, optimize=False].dyad(jj.Noun(List[Float64]()), jj.Noun(List[Float64]()))

    _length_error[jj.scipy_spatial_distance_cityblock]()
    _length_error[jj.scipy_spatial_distance_braycurtis]()
    _length_error[jj.scipy_spatial_distance_canberra]()
    _length_error[jj.scipy_spatial_distance_euclidean]()
    _length_error[jj.scipy_spatial_distance_chebyshev]()


def main() raises:
    _finite_fixtures()
    _canberra_nonfinites()
    _domain_witnesses()
    print("Spatial phrases: optimized and recursive results match typed Float64 bits on the stated domains.")
    print("Checked Euclidean, Chebyshev and vector-length domain boundaries; sqeuclidean is excluded.")
