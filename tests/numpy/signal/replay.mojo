"""Test the typed signal API and replay the NumPy oracle without Python."""

from std.collections import List
from std.math import isinf, isnan
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, NumpySignalMode, numpy_convolve, numpy_correlate
from mojj._accelerate import load_ddot, open_ddot_library
from mojj.numpy_signal import _signal
from oracle import oracle


def provider_and_fallback() raises:
    var large = List[Float64](length=12, fill=0.)
    large[0] = 1e308
    large[1] = 1e308
    large[2] = -1e308
    large[3] = -1e308
    var ones = List[Float64](length=12, fill=1.)
    var a = Noun(large)
    var v = Noun(ones)
    var mode = NumpySignalMode.VALID
    var missing = "/unavailable-mojj-accelerate-library"
    assert_true(isinf(_signal[False](a, v, mode, missing).float_values[0]))
    assert_true(isinf(_signal[True](a, v, mode, missing).float_values[0]))
    # Independent of which reduction order the installed BLAS chooses.
    var handle = open_ddot_library()
    if handle:
        var dot = load_ddot(handle.value())
        var expected = dot.apply(large, 0, ones, 0, 12)
        var actual = numpy_correlate(a, v).float_values[0]
        assert_true(actual == expected or (isnan(expected) and isnan(actual)))
        assert_equal(dot.apply(large, 12, ones, 12, 0), 0.0)
        with assert_raises(contains="LP64"):
            _ = dot.apply(large, 1, ones, 0, 12)
        with assert_raises(contains="LP64"):
            _ = dot.apply(large, 0, ones, 1, 12)
        with assert_raises(contains="LP64"):
            _ = dot.apply(large, -1, ones, 0, 1)
        with assert_raises(contains="LP64"):
            _ = dot.apply(large, 0, ones, 0, -1)
        with assert_raises(contains="LP64"):
            _ = dot.apply(large, 0, ones, 0, Int(Int32.MAX) + 1)


def main() raises:
    var a = Noun(List[Float64]([1., 2., 3.]))
    var v = Noun(List[Float64]([2., -1.]))
    var expected = List[Float64]([2., 3., 4., -3.])
    assert_equal(numpy_convolve(a, v).as_floats(), expected)
    assert_equal(Expr["numpy_convolve"].dyad(a, v).as_floats(), expected)
    assert_equal(Expr["numpy_convolve"].describe(), "numpy_convolve")
    with assert_raises(contains="requires two arguments"):
        _ = Expr["numpy_convolve"].monad(a)
    comptime assert Expr["numpy_convolve axis 0"].ast.error != ""
    var isolated = Expr["numpy_convolve"].dyad(a, v)
    isolated.float_values[0] = 99.
    assert_equal(a.float_values[0], 1.)
    var corr = List[Float64]([0., 1.])
    assert_equal(numpy_correlate(a, v).as_floats(), corr)
    assert_equal(Expr["numpy_correlate"].dyad(a, v).as_floats(), corr)
    assert_equal(numpy_correlate(v, a).as_floats(), Expr["numpy_correlate"].dyad(v, a).as_floats())
    assert_equal(Expr["numpy_correlate"].describe(), "numpy_correlate")
    with assert_raises(contains="requires two arguments"):
        _ = Expr["numpy_correlate"].monad(a)
    comptime assert Expr["numpy_correlate axis 0"].ast.error != ""
    var corr_isolated = Expr["numpy_correlate"].dyad(a, v)
    corr_isolated.float_values[0] = 99.
    assert_equal(a.float_values[0], 1.)
    var empty = Noun(List[Float64]())
    with assert_raises(contains="nonempty"):
        _ = numpy_convolve(empty, a)
    with assert_raises(contains="nonempty"):
        _ = Expr["numpy_convolve"].dyad(empty, a)
    with assert_raises(contains="nonempty"):
        _ = numpy_correlate(a, empty)
    with assert_raises(contains="nonempty"):
        _ = Expr["numpy_correlate"].dyad(empty, a)
    with assert_raises(contains="one-dimensional"):
        _ = numpy_convolve(a, Noun(1.))
    with assert_raises(contains="one-dimensional"):
        _ = Expr["numpy_convolve"].dyad(a, Noun(1.))
    with assert_raises(contains="one-dimensional"):
        _ = numpy_correlate(a.with_shape([1, 3]), v)
    with assert_raises(contains="one-dimensional"):
        _ = Expr["numpy_correlate"].dyad(a.with_shape([1, 3]), v)
    with assert_raises(contains="require Float64"):
        _ = numpy_correlate(Noun(List[Int]([1])), v)
    var malformed = a.copy()
    malformed._dimensions.append(3)
    with assert_raises(contains="malformed"):
        _ = numpy_convolve(malformed, v)
    with assert_raises(contains="unknown NumPy signal mode"):
        _ = numpy_convolve(a, v, NumpySignalMode(-1))
    provider_and_fallback()
    oracle()
