"""Direct-axis prototype probes; compile against the checker's temporary overlay."""
from std.collections import List
from std.testing import assert_equal, assert_raises, assert_true

import mojj as jj
from mojj._syntax import parse
from trial import emit, noun, same


def probe[kept_mean: StringLiteral, center: StringLiteral](
    name: String, y: jj.Noun, recording_axis: Int,
) raises:
    var before = y.copy()
    var axis = jj.Noun(recording_axis)
    var means = jj.numpy_mean(y, recording_axis, keepdims=True)
    var expected = jj.numpy_subtract(y, means)
    var actual_mean = jj.Expr[kept_mean].dyad(axis, y)
    var actual_center = jj.Expr[center].dyad(axis, y)
    same(jj.Expr["numpy.mean"].dyad(axis, y), jj.numpy_mean(y, recording_axis))
    same(actual_mean, means)
    same(actual_center, expected)
    emit(name, "typed-mean", means)
    emit(name, "direct-mean", actual_mean)
    emit(name, "typed-center", expected)
    emit(name, "direct-center", actual_center)
    # A real literal 0/1 is Bool, rather than an Int noun, in authored code.
    if recording_axis == 0 or recording_axis == 1:
        var boolean_axis = jj.Noun(recording_axis == 1)
        same(jj.Expr[kept_mean].dyad(boolean_axis, y), means)
        same(jj.Expr[center].dyad(boolean_axis, y), expected)
    same(y, before)
    assert_equal(axis.as_int(), recording_axis)


def invalid[kept_mean: StringLiteral, center: StringLiteral](
    name: String, y: jj.Noun, recording_axis: Int,
) raises:
    var before = y.copy()
    with assert_raises(contains="numpy axis out of range"):
        _ = jj.numpy_mean(y, recording_axis, keepdims=True)
    with assert_raises(contains="numpy axis out of range"):
        _ = jj.Expr["numpy.mean"].dyad(jj.Noun(recording_axis), y)
    with assert_raises(contains="numpy axis out of range"):
        _ = jj.Expr[kept_mean].dyad(jj.Noun(recording_axis), y)
    with assert_raises(contains="numpy axis out of range"):
        _ = jj.Expr[center].dyad(jj.Noun(recording_axis), y)
    same(y, before)
    print("REJECT|" + name + "|" + String(recording_axis))


def bad_axis[kept_mean: StringLiteral, center: StringLiteral](axis: jj.Noun) raises:
    var y = jj.Noun(List[Float64]([1., 2., 3., 10., 14., 18.])).with_shape([2, 3])
    var before = y.copy()
    with assert_raises(contains="axis argument must be an Int or Bool scalar"):
        _ = jj.Expr["numpy.mean"].dyad(axis, y)
    # Composite evaluation computes keptShape first. For this supported rank-2
    # source, malformed axis nouns must still fail, rather than wrap or flatten.
    with assert_raises():
        _ = jj.Expr[kept_mean].dyad(axis, y)
    with assert_raises():
        _ = jj.Expr[center].dyad(axis, y)
    same(y, before)


def boundaries[kept_mean: StringLiteral, center: StringLiteral]() raises:
    var y = jj.Noun(List[Float64]([1., 2., 3., 10., 14., 18.])).with_shape([2, 3])
    # Existing monadic and literal-axis calls keep their kernels and shapes.
    same(jj.Expr["numpy.mean"].monad(y), jj.numpy_mean(y))
    same(jj.Expr["numpy.mean axis 0"].monad(y), jj.numpy_mean(y, 0))
    same(jj.Expr["numpy.mean axis _1"].monad(y), jj.numpy_mean(y, -1))
    same(jj.Expr["numpy.mean"].monad(jj.Noun(2.)), jj.numpy_mean(jj.Noun(2.)))
    with assert_raises(contains="requires one argument"):
        _ = jj.Expr["numpy.mean axis 0"].dyad(jj.Noun(-1), y)
    with assert_raises(contains="requires one argument"):
        _ = jj.Expr["numpy.sum"].dyad(jj.Noun(0), y)
    with assert_raises(contains="requires one argument"):
        _ = jj.Expr["numpy.prod"].dyad(jj.Noun(0), y)
    assert_true("axis requires an integer literal" in parse("numpy.mean axis recordingAxis").error)
    assert_true("unknown word" in parse("numpy_mean").error)
    assert_true(parse("numpy.mean keepdims").error != "")
    assert_equal(jj.Expr["numpy.mean"].describe(), "numpy.mean")
    assert_equal(jj.Expr["numpy.mean axis _1"].describe(), "numpy.mean axis _1")
    print("DESCRIPTION|" + jj.Expr[center].describe())

    bad_axis[kept_mean, center](jj.Noun(0.))
    bad_axis[kept_mean, center](jj.Noun(-1.))
    bad_axis[kept_mean, center](jj.Noun(0.5))
    bad_axis[kept_mean, center](jj.Noun(List[Int]([0])))
    bad_axis[kept_mean, center](jj.Noun(List[Int]()))
    bad_axis[kept_mean, center](jj.Noun(List[Bool]([True])))
    bad_axis[kept_mean, center](jj.Noun(List[Int]([0])).with_shape([1, 1]))
    var malformed = jj.Noun(0)
    malformed.int_values.append(7)
    with assert_raises(contains="malformed Int64 noun storage"):
        _ = jj.Expr["numpy.mean"].dyad(malformed, y)

    # The scientific domain is still owned Float64 data, including empty data.
    var integers = jj.Noun(List[Int]([1, 2, 3]))
    var booleans = jj.Noun(List[Bool]([True, False]))
    var empty_ints = jj.Noun(List[Int]())
    with assert_raises(contains="require Float64 nouns"):
        _ = jj.Expr[center].dyad(jj.Noun(0), integers)
    with assert_raises(contains="require Float64 nouns"):
        _ = jj.Expr[center].dyad(jj.Noun(0), booleans)
    with assert_raises(contains="require Float64 nouns"):
        _ = jj.Expr[center].dyad(jj.Noun(0), empty_ints)
    print("BOUNDARIES|PASS")


def cancellation[kept_mean: StringLiteral, center: StringLiteral]() raises:
    var y = jj.Noun(List[Float64]([
        1e16, 2e16, 1., 2., -1e16, -2e16, 1., 2.,
        3., 6., -2., -4., 0.125, 0.25, 0., 0.,
    ])).with_shape([8, 2])
    var means = jj.Expr[kept_mean].dyad(jj.Noun(0), y)
    var centered = jj.Expr[center].dyad(jj.Noun(0), y)
    # Exact binary fractions pin the current direct reduction, independently
    # of the typed-vs-phrase equivalence checks in probe().
    same(means, jj.Noun(List[Float64]([0.265625, 0.53125])).with_shape([1, 2]))
    same(centered, jj.Noun(List[Float64]([
        1e16, 2e16, 0.734375, 1.46875, -1e16, -2e16, 0.734375, 1.46875,
        2.734375, 5.46875, -2.265625, -4.53125,
        -0.140625, -0.28125, -0.265625, -0.53125,
    ])).with_shape([8, 2]))
    var permuted = jj.numpy_mean(jj.Expr["transpose"].dyad(jj.Noun(0), y), -1)
    same(permuted, jj.Noun(List[Float64]([0.140625, 0.28125])))
    print("CANCELLATION|direct preserved; transposed control differs")
