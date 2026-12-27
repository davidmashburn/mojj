from std.collections import List
from std.memory import bitcast
from std.testing import assert_raises, assert_true

from mojj import Expr, Noun, numpy_sqrt, numpy_std, numpy_var
from mojj.nouns import shape_size
from _checks import check, noun


def repeated(pattern: List[UInt64], dims: List[Int]) raises -> Noun:
    var count = shape_size(dims)
    var data = List[Float64](capacity=count)
    for index in range(count):
        data.append(bitcast[DType.float64](pattern[index % len(pattern)]))
    var y = Noun.from_owned_float64(data^)
    y.set_shape(dims)
    return y^


def outputs(
    name: String, y: Noun, axis: Optional[Int], ddof: Int,
    var_bits: List[UInt64], std_bits: List[UInt64], dims: List[Int], kept_dims: List[Int],
) raises:
    var exact = List[Float64](length=len(var_bits), fill=0)
    for keep in [False, True]:
        var shape = kept_dims.copy() if keep else dims.copy()
        var v = numpy_var(y, axis, ddof=ddof, keepdims=keep)
        var s = numpy_std(y, axis, ddof=ddof, keepdims=keep)
        check(name + " var", v, noun(var_bits, shape), exact)
        check(name + " std", s, noun(std_bits, shape), exact)
        var composed = numpy_sqrt(v)
        assert_true(composed.same_shape(s))
        for i in range(s.length()):
            assert_true(
                bitcast[DType.uint64](composed.at(i).as_float())
                == bitcast[DType.uint64](s.at(i).as_float()),
                name + " sqrt of variance must match std bits",
            )


def contract() raises:
    var matrix = Noun(List[Float64]([1., 3., 2., 8.])).with_shape([2, 2])
    check("phrase std", Expr["numpy.std axis _1"].monad(matrix), numpy_std(matrix, 1), [0., 0.])
    check("phrase var", Expr["numpy.var axis 1"].monad(matrix), numpy_var(matrix, 1), [0., 0.])
    check("phrase population variance", Expr["numpy.var"].monad(matrix), numpy_var(matrix), [0.])
    var y = Noun(List[Float64]([0., 4.]))
    assert_true(numpy_var(y).as_float() == 4.)
    assert_true(numpy_std(y).as_float() == 2.)
    with assert_raises(contains="require Float64"):
        _ = numpy_std(Noun(2))
    with assert_raises(contains="require Float64"):
        _ = numpy_var(Noun(True))
    for axis in [0, -1, Int.MIN, Int.MAX]:
        with assert_raises(contains="axis out of range"):
            _ = numpy_var(Noun(1.), axis)
        with assert_raises(contains="axis out of range"):
            _ = numpy_std(Noun(1.), axis, keepdims=True)
    for axis in [1, -2, Int.MIN, Int.MAX]:
        with assert_raises(contains="axis out of range"):
            _ = numpy_var(y, axis, keepdims=True)
    var empty = Noun(List[Float64]()).with_shape([Int.MAX, 0])
    with assert_raises(contains="storage byte count overflows Int"):
        _ = numpy_std(empty, 1)
    y._dimensions = [2]
    with assert_raises(contains="malformed"):
        _ = numpy_var(y)

    # A signaling NaN input becomes a quiet NaN even on the scalar fast path.
    var snan = bitcast[DType.float64](UInt64(0x7ff0000000000023))
    for result in [numpy_var(Noun(snan)), numpy_std(Noun(snan))]:
        assert_true(bitcast[DType.uint64](result.as_float()) & 0x0008000000000000 != 0)
