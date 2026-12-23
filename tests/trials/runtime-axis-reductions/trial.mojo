"""Compare runtime axes supplied to a bare reduction with the typed kernel."""
from std.memory import bitcast
from std.sys import argv
from std.testing import assert_equal, assert_raises, assert_true
import mojj as jj
from mojj import Noun, Expr
from mojj._axis_reductions import _ReductionKernel, REDUCTIONS


comptime STRICT = "strict"
comptime BASELINE = "baseline"
comptime PERMISSIVE = "permissive"


def invalid_axis(strict: Bool) -> String:
    return "expected an Int scalar axis" if strict else "expected an Int or Bool scalar axis"


def same(actual: Noun, expected: Noun) raises:
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.rank, expected.rank)
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.length(), expected.length())
    for i in range(actual.length()):
        var a = actual.at(i)
        var b = expected.at(i)
        if a.is_float64():
            assert_equal(bitcast[DType.uint64](a.float_value), bitcast[DType.uint64](b.float_value))
        elif a.is_int():
            assert_equal(a.int_value, b.int_value)
        else:
            assert_equal(a.bool_value, b.bool_value)


def variance(y: Noun, axis: Optional[Int], *, keepdims: Bool) raises -> Noun:
    return jj.numpy_var(y, axis, keepdims=keepdims)


def deviation(y: Noun, axis: Optional[Int], *, keepdims: Bool) raises -> Noun:
    return jj.numpy_std(y, axis, keepdims=keepdims)


def compare[word: StringLiteral, kernel: _ReductionKernel](
    y: Noun, axis: Int, x: Noun,
) raises -> Bool:
    var expected: Noun
    try:
        expected = kernel(y, axis, keepdims=False)
    except e:
        var message = String(e)
        try:
            _ = Expr[word].dyad(x, y)
        except other:
            assert_equal(String(other), message)
            return False
        raise Error(String(word) + " should have rejected: " + message)
    same(Expr[word].dyad(x, y), expected)
    return True


def trial[word: StringLiteral, kernel: _ReductionKernel](baseline: Bool, strict: Bool) raises:
    comptime literal = word + " axis _1"
    var y = Noun(List[Float64]([1., 2., 3., 10., 14., 18.])).with_shape([2, 3])
    assert_equal(Expr[word].describe(), String(word))
    assert_equal(Expr[literal].describe(), String(literal))
    same(Expr[word].monad(y), kernel(y, None, keepdims=False))
    same(Expr[literal].monad(y), kernel(y, -1, keepdims=False))
    with assert_raises(contains="requires one argument"):
        _ = Expr[literal].dyad(Noun(-1), y)
    if baseline:
        with assert_raises(contains="requires one argument"):
            _ = Expr[word].dyad(Noun(0), y)
        print(word, "baseline")
        return

    var a = bitcast[DType.float64](UInt64(0x7ff8000000000001))
    var b = bitcast[DType.float64](UInt64(0xfff8000000000002))
    var cube = Noun(List[Float64]([
        a, b, -0., 0., 5., 5., 1e16, 1., -1e16, 1., 3., -2.,
    ])).with_shape([2, 2, 3])
    var long_lane = List[Float64]()
    for i in range(258):
        long_lane.append(1e16 if i % 3 == 0 else (-1e16 if i % 3 == 2 else 1.))
    var cases = List[Noun]()
    cases.append(Noun(-0.))
    cases.append(Noun(List[Float64]([a, b, 1.])))
    cases.append(y.copy())
    cases.append(cube^)
    cases.append(Noun(long_lane^).with_shape([2, 129]))
    cases.append(Noun(List[Float64]()).with_shape([0, 3]))
    cases.append(Noun(List[Float64]()).with_shape([2, 0, 3]))
    cases.append(Noun(List[Int]([0, 1, -2, (1 << 53) + 1])).with_shape([2, 2]))
    cases.append(Noun(List[Bool]([True, False, True, True])).with_shape([2, 2]))
    var passed = 0
    var rejected = 0
    var scalar_zero = False
    for i in range(len(cases)):
        ref source = cases[i]
        var before = source.copy()
        var rank = max(1, source.rank)
        for axis in range(-rank - 1, rank + 1):
            var success = compare[word, kernel](source, axis, Noun(axis))
            if source.is_scalar() and axis == 0:
                scalar_zero = success
            if axis == -rank - 1 or axis == rank:
                assert_true(not success)
            if axis == 0 or axis == 1:
                if strict:
                    with assert_raises(contains=invalid_axis(strict)):
                        _ = Expr[word].dyad(Noun(axis == 1), source)
                else:
                    assert_equal(compare[word, kernel](source, axis, Noun(axis == 1)), success)
            passed += Int(success)
            rejected += Int(not success)
        same(source, before)
    var invalids = List[Noun]()
    invalids.append(Noun(0.))
    invalids.append(Noun(-1.0))
    invalids.append(Noun(0.5))
    invalids.append(Noun(List[Int]([1])))
    invalids.append(Noun(List[Int]()))
    invalids.append(Noun(List[Bool]([False])))
    for i in range(len(invalids)):
        ref invalid = invalids[i]
        with assert_raises(contains=invalid_axis(strict)):
            _ = Expr[word].dyad(invalid, y)
    var malformed = Noun(0)
    malformed.int_values.append(1)
    with assert_raises():
        _ = Expr[word].dyad(malformed, y)
    assert_true(not compare[word, kernel](y, Int.MIN, Noun(Int.MIN)))
    assert_true(not compare[word, kernel](y, Int.MAX, Noun(Int.MAX)))
    assert_equal(passed + rejected, 54)
    assert_equal(scalar_zero, word != "numpy.mean" and word != "numpy.var" and word != "numpy.std")
    print(word, passed, rejected, scalar_zero)


def boolean_sentence[axis: StringLiteral](y: Noun, selected: Int, strict: Bool) raises:
    comptime expression = Expr[axis + " numpy.mean (2 2 reshape 1.0 2.0 3.0 8.0)"]
    if strict:
        with assert_raises(contains=invalid_axis(strict)):
            _ = expression.value()
    else:
        same(expression.value(), jj.numpy_mean(y, selected))


def boundaries(baseline: Bool, strict: Bool) raises:
    var y = Noun(List[Float64]([1., 2., 3., 8.])).with_shape([2, 2])
    var weights = Noun(List[Float64]([1., 3.]))
    same(Expr["numpy.average axis _1"].dyad(y, weights), jj.numpy_average(y, -1, weights=weights))
    var full = Noun(List[Float64]([1., 2., 3., 4.])).with_shape([2, 2])
    same(Expr["numpy.average"].dyad(y, full), jj.numpy_average(y, weights=full))
    with assert_raises(contains="requires one argument"):
        _ = Expr["numpy.cumsum"].dyad(Noun(0), y)
    with assert_raises(contains="requires one argument"):
        _ = Expr["numpy.diff"].dyad(Noun(0), y)
    if baseline:
        return
    # Both literals and computed predicates are Bool. A reduction can
    # explicitly convert a mask to an integer count in either policy.
    boolean_sentence["0"](y, 0, strict)
    boolean_sentence["1"](y, 1, strict)
    boolean_sentence["(numpy.isfinite 2.0)"](y, 1, strict)
    same(Expr["(numpy.sum 0) numpy.mean (2 2 reshape 1.0 2.0 3.0 8.0)"].value(), jj.numpy_mean(y, 0))
    same(Expr["(numpy.sum 1) numpy.mean (2 2 reshape 1.0 2.0 3.0 8.0)"].value(), jj.numpy_mean(y, 1))
    same(Expr["(tally 7) numpy.mean (2 2 reshape 1.0 2.0 3.0 8.0)"].value(), jj.numpy_mean(y, 1))
    same(Expr["_1 numpy.mean (2 2 reshape 1.0 2.0 3.0 8.0)"].value(), jj.numpy_mean(y, -1))
    same(Expr["square of numpy.mean"].dyad(Noun(0), y), Noun(List[Float64]([4., 25.])))
    var axes = Noun(List[Int]([0, 1]))
    with assert_raises(contains=invalid_axis(strict)):
        _ = Expr["numpy.mean"].dyad(axes, y)
    # Explicit rank visits one scalar axis per cell and stacks the vectors.
    same(Expr["numpy.mean rank 0 _"].dyad(axes, y),
         Noun(List[Float64]([2., 5., 1.5, 5.5])).with_shape([2, 2]))


def main() raises:
    var args = argv()
    assert_equal(len(args), 2)
    assert_true(args[1] == BASELINE or args[1] == PERMISSIVE or args[1] == STRICT)
    var baseline = args[1] == BASELINE
    var strict = args[1] == STRICT
    boundaries(baseline, strict)
    comptime assert len(REDUCTIONS) == 11
    trial["numpy.sum", jj.numpy_sum](baseline, strict)
    trial["numpy.prod", jj.numpy_prod](baseline, strict)
    trial["numpy.mean", jj.numpy_mean](baseline, strict)
    trial["numpy.min", jj.numpy_min](baseline, strict)
    trial["numpy.max", jj.numpy_max](baseline, strict)
    trial["numpy.var", variance](baseline, strict)
    trial["numpy.std", deviation](baseline, strict)
    trial["numpy.all", jj.numpy_all](baseline, strict)
    trial["numpy.any", jj.numpy_any](baseline, strict)
    trial["numpy.argmax", jj.numpy_argmax](baseline, strict)
    trial["numpy.argmin", jj.numpy_argmin](baseline, strict)
    trial["numpy.count_nonzero", jj.numpy_count_nonzero](baseline, strict)
    trial["numpy.nanmin", jj.numpy_nanmin](baseline, strict)
    trial["numpy.nanmax", jj.numpy_nanmax](baseline, strict)
    trial["numpy.nansum", jj.numpy_nansum](baseline, strict)
    trial["numpy.nanprod", jj.numpy_nanprod](baseline, strict)
    trial["numpy.nanmean", jj.numpy_nanmean](baseline, strict)
    trial["numpy.ptp", jj.numpy_ptp](baseline, strict)
