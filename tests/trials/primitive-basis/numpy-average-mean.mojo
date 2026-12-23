"""Check the NumPy average monad's delegation boundary and weighted valence."""

from std.math import isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, numpy_average, numpy_mean
from mojj._mapped_numpy_sum import _supports_mapped_numpy_sum
from mojj._syntax import Kind, parse
from mojj.nouns import Noun
from mojj.strings import _Verb


def _same_float64(x: Noun, y: Noun) raises:
    assert_true(x.is_float64() and y.is_float64())
    assert_equal(x.dims(), y.dims())
    if x.is_scalar():
        assert_equal(
            bitcast[DType.uint64](x.float_value), bitcast[DType.uint64](y.float_value)
        )
    else:
        for i in range(x.length()):
            assert_equal(
                bitcast[DType.uint64](x.float_values[i]),
                bitcast[DType.uint64](y.float_values[i]),
            )


comptime ByTranspose = "numpy.transpose right numpy.mean"
comptime ByTake = "(numpy.take bind (shape 0)) right numpy.mean"
comptime Layout = Expr[ByTranspose]
comptime EmptyTake = Expr[ByTake]


def _accepted(y: Noun) raises:
    var expected = Expr["numpy.average"].monad(y)
    _same_float64(Layout.monad(y), expected)
    _same_float64(EmptyTake.monad(y), expected)


def _rejected(y: Noun, reason: String) raises:
    with assert_raises(contains=reason):
        _ = Expr["numpy.average"].monad(y)
    with assert_raises(contains=reason):
        _ = Layout.monad(y)
    with assert_raises(contains=reason):
        _ = EmptyTake.monad(y)


def _guarded_mean() raises:
    comptime Native = _Verb["numpy.average", Expr["numpy.average"].ast.root]
    assert_equal(_Verb[ByTranspose, Layout.ast.root].monad_rank(), Native.monad_rank())
    assert_equal(_Verb[ByTake, EmptyTake.ast.root].monad_rank(), Native.monad_rank())
    var terms = List[Float64]([
        1e16, 1., -1e16, -0., 0., bitcast[DType.float64](UInt64(1)),
        bitcast[DType.float64](UInt64(0x7ff0000000000000)),
        bitcast[DType.float64](UInt64(0xfff0000000000000)),
        bitcast[DType.float64](UInt64(0x7ff0000000000001)),
        bitcast[DType.float64](UInt64(0xfff8000000001234)),
    ])
    for x in terms:
        _accepted(Noun(x))
    for length in [0, 1, 2, 3, 7, 8, 9, 127, 128, 129, 255, 256, 257]:
        for offset in range(len(terms)):
            var data = List[Float64]()
            for i in range(length):
                data.append(terms[(offset + i) % len(terms)])
            var y = Noun(data^)
            _accepted(y)
            _accepted(y.with_shape([1, length, 1]))
    for rank in range(2, 65):
        var dims = List[Int](length=rank, fill=1)
        dims[0] = 2
        dims[rank - 1] = 3
        _accepted(Noun(List[Float64]([1e16, 2., -1e16, 1., -0., -1.])).with_shape(dims))
        dims[rank - 1] = 0
        dims[0] = Int.MAX // 8
        _accepted(Noun(List[Float64]()).with_shape(dims))
        dims[0] += 1
        _rejected(Noun(List[Float64]()).with_shape(dims), "shape byte count overflows Int")
    _rejected(Noun(1.).with_shape(List[Int](length=65, fill=1)), "supports at most 64 dimensions")
    for y in [Noun(True), Noun(7), Noun(List[Bool]()), Noun(List[Int]([4, 2]))]:
        _rejected(y, "require Float64")
    var data = Noun(List[Float64]([1.0, 2.0]))
    data.bool_values.append(True)
    _rejected(data, "malformed Float64 noun storage")


def _empty_and_layout() raises:
    # Zero atoms, smallest possible rank for an explicit-axis empty output.
    var empty = Noun(List[Float64]()).with_shape([0, 0])
    var mean = Expr["numpy.mean axis 0"].monad(empty)
    assert_true(mean.is_float64())
    assert_equal(mean.dims(), [0])
    with assert_raises(contains="division by zero for an empty output"):
        _ = Expr["numpy.average axis 0"].monad(empty)
    assert_equal(numpy_mean(empty, 0, keepdims=True).dims(), [1, 0])
    with assert_raises(contains="division by zero for an empty output"):
        _ = numpy_average(empty, 0, keepdims=True)
    _same_float64(Expr["numpy.average"].monad(empty), Expr["numpy.mean"].monad(empty))
    assert_true(isnan(numpy_average(empty).float_value))

    var empty_lanes = Noun(List[Float64]()).with_shape([0, 1])
    _same_float64(numpy_average(empty_lanes, 0), numpy_mean(empty_lanes, 0))
    assert_true(isnan(numpy_average(empty_lanes, 0).float_values[0]))

    var high = Noun(1.0).with_shape(List[Int](length=65, fill=1))
    assert_equal(Expr["numpy.mean"].monad(high).float_value, 1.0)
    with assert_raises(contains="supports at most 64 dimensions"):
        _ = Expr["numpy.average"].monad(high)

    var wide_empty = Noun(List[Float64]()).with_shape([0, Int.MAX // 8 + 1])
    assert_true(isnan(Expr["numpy.mean"].monad(wide_empty).float_value))
    with assert_raises(contains="shape byte count overflows Int"):
        _ = Expr["numpy.average"].monad(wide_empty)


def _numeric() raises:
    for y in [Noun(2), Noun(True)]:
        with assert_raises(contains="require Float64"):
            _ = Expr["numpy.average"].monad(y)
        with assert_raises(contains="require Float64"):
            _ = Expr["numpy.mean"].monad(y)
    with assert_raises(contains="axis out of range"):
        _ = Expr["numpy.average axis _1"].monad(Noun(2.0))
    with assert_raises(contains="axis out of range"):
        _ = Expr["numpy.mean axis _1"].monad(Noun(2.0))
    _same_float64(numpy_average(Noun(-0.0)), numpy_mean(Noun(-0.0)))

    # Cover both pairwise boundaries and a strided axis using cancellation.
    var terms = List[Float64]([1e16, 1.0, -1e16, -0.0])
    for extent in [7, 8, 9, 127, 128, 129]:
        var data = List[Float64]()
        for i in range(extent * 3):
            data.append(terms[i % len(terms)])
        var y = Noun(data^).with_shape([3, extent])
        _same_float64(numpy_average(y), numpy_mean(y))
        _same_float64(numpy_average(y, 0), numpy_mean(y, 0))
        _same_float64(numpy_average(y, -1), numpy_mean(y, -1))


def _parser_and_contexts() raises:
    var average = parse("numpy.average axis _1")
    var mean = parse("numpy.mean axis _1")
    assert_equal(average.error, "")
    assert_equal(mean.error, "")
    assert_true(average.nodes[average.root].kind == Kind.NUMPY_AVERAGE)
    assert_true(mean.nodes[mean.root].kind == Kind.NUMPY_MEAN)
    for ast in [average^, mean^]:
        var axis = ast.nodes[ast.nodes[ast.root].a]
        assert_true(axis.kind == Kind.LITERAL)
        assert_equal(ast.numbers[axis.a].integer, -1)
    for phrase in ["numpy.average axis 0.0", "numpy.mean axis 0.0"]:
        assert_true("axis requires an integer literal" in parse(phrase).error)
    assert_true("'numpy.average' in this scalar role" in parse("numpy.average derivative").error)
    assert_true("'numpy.mean' in this scalar role" in parse("numpy.mean derivative").error)
    assert_true("'numpy.average' in this scalar role" in parse("numpy.average axis 0 derivative").error)
    assert_true("'numpy.mean' in this scalar role" in parse("numpy.mean axis 0 derivative").error)
    assert_equal(Expr["numpy.average axis _1"].describe(), "numpy.average axis _1")
    assert_equal(Expr["numpy.mean axis _1"].describe(), "numpy.mean axis _1")

    var data = Noun(List[Float64]([1.0, 2.0, 4.0, 3.0, 4.0, 8.0])).with_shape([2, 3])
    _same_float64(
        Expr["numpy.average axis _1"].monad(data),
        Expr["numpy.mean axis _1"].monad(data),
    )
    _same_float64(
        Expr["numpy.average axis _1 rank 2"].monad(data.with_shape([1, 2, 3])),
        Expr["numpy.mean axis _1 rank 2"].monad(data.with_shape([1, 2, 3])),
    )
    var weights = Noun(List[Float64]([1.0, 0.0, 1.0]))
    assert_equal(Expr["numpy.average axis _1"].dyad(data, weights).float_values, [2.5, 5.5])
    with assert_raises(contains="requires one argument"):
        _ = Expr["numpy.mean axis _1"].dyad(data, weights)
    with assert_raises(contains="requires an axis"):
        _ = Expr["numpy.average"].dyad(data, weights)
    var full = Noun(List[Float64]([1.0, 0.0, 1.0, 1.0, 0.0, 1.0])).with_shape([2, 3])
    assert_equal(Expr["numpy.average"].dyad(data, full).float_value, 4.0)
    with assert_raises(contains="weights sum to zero"):
        _ = Expr["numpy.average axis _1"].dyad(data, Noun(List[Float64]([1.0, 0.0, -1.0])))

    var avg_map = parse("numpy.average of numpy.absolute")
    var mean_map = parse("numpy.mean of numpy.absolute")
    var mean_axis = parse("numpy.mean axis _1 of numpy.absolute")
    assert_true(not _supports_mapped_numpy_sum(avg_map, avg_map.root))
    assert_true(_supports_mapped_numpy_sum(mean_map, mean_map.root))
    assert_true(not _supports_mapped_numpy_sum(mean_axis, mean_axis.root))
    _same_float64(
        Expr["numpy.average of numpy.absolute"].monad(data),
        Expr["numpy.mean of numpy.absolute"].monad(data),
    )
    var high = Noun(-1.0).with_shape(List[Int](length=65, fill=1))
    assert_equal(Expr["numpy.mean of numpy.absolute"].monad(high).float_value, 1.0)
    with assert_raises(contains="supports at most 64 dimensions"):
        _ = Expr["numpy.average of numpy.absolute"].monad(high)


def main() raises:
    _guarded_mean()
    _empty_and_layout()
    _numeric()
    _parser_and_contexts()
    print("NumPy average/mean counterexamples, numeric controls, and parsed contexts passed")
