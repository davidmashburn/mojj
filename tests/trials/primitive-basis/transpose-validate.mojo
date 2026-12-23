"""Typed witness for the parser-billed transpose guard and its limits."""

from std.memory import bitcast
from std.testing import assert_equal, assert_true

from mojj import Expr, Noun, numpy_positive
from mojj._numpy_verbs import NumpyVerb
from mojj._session import Session
from mojj._syntax import Kind
from mojj._verb_base import Verb
from mojj.arrays import ShapeReshape, Transpose
from mojj.nouns import NounDType, NounProvider
from mojj.verbs import BindRightNoun, Fork, Right


struct ShapeZero(NounProvider):
    @staticmethod
    def value() raises -> Noun:
        return ShapeReshape.monad(Noun(False))

    @staticmethod
    def describe() -> String:
        return "shape 0"


comptime Probe = BindRightNoun[NumpyVerb[Kind.NUMPY_TAKE], ShapeZero]
comptime RealShape = Expr["shape of numpy.real"]
comptime Guard = Fork[Probe, Right, ShapeReshape]


def error_of[Op: Verb](source: Noun) -> String:
    try:
        _ = Op.monad(source)
    except error:
        return String(error)
    return ""


def real_shape_error(source: Noun) -> String:
    try:
        _ = RealShape.monad(source)
    except error:
        return String(error)
    return ""


def expect_error(source: Noun, message: String) raises:
    assert_equal(error_of[Transpose](source), message)
    assert_equal(error_of[Guard](source), message)
    assert_equal(real_shape_error(source), message)


def check_malformed() raises:
    var source = Noun(7)
    source.dtype = NounDType(-1)
    source.rank = -1
    source.float_values.append(2.0)
    expect_error(source, "numpy kernel requires a Bool noun")
    source.dtype = NounDType.INT
    expect_error(source, "malformed Int64 noun rank")

    source.rank = 2
    source._dimensions = [-1, 0]
    expect_error(source, "malformed Int64 noun storage")
    source.float_values.clear()
    source._dimensions = [-1]
    expect_error(source, "malformed Int64 noun shape")
    source.rank = 4
    source._dimensions = [Int.MAX, 2, 0, -1]
    expect_error(source, "shape axes must be nonnegative")
    source.rank = 2
    source._dimensions = [Int.MAX, 2]
    expect_error(source, "shape atom count overflows Int")
    source._dimensions = [1, 1]
    expect_error(source, "malformed Int64 noun shape")

    source = Noun(7)
    source._dimensions = [1]
    source.int_values.append(7)
    expect_error(source, "malformed Int64 noun shape")
    source._dimensions.clear()
    expect_error(source, "malformed Int64 noun storage")

    var real = Noun(List[Float64]([1.25]))
    real.bool_values.append(False)
    expect_error(real, "malformed Float64 noun storage")
    real.bool_values.clear()
    real._dimensions = [1]
    expect_error(real, "malformed Float64 noun shape")
    var bits = Noun(List[Bool]([True]))
    bits.int_values.append(1)
    expect_error(bits, "malformed Bool noun storage")


def check_valid() raises:
    var array = Noun(List[Int]([3, 4])).with_shape([1, 2])
    var probe = Probe.monad(array)
    assert_true(probe.is_int() and probe.is_vector() and probe.length() == 0)
    assert_equal(Guard.monad(array).as_ints(), [1, 2])
    assert_equal(Guard.monad(Noun(True)).as_ints(), List[Int]())

    var dims = List[Int](length=65, fill=1)
    dims[0] = 2
    var high = Noun(List[Bool]([True, False])).with_shape(dims)
    var transposed = Transpose.monad(high)
    assert_equal(transposed.rank, 65)
    assert_equal(transposed.axis_length(64), 2)
    assert_equal(error_of[Guard](high), "numpy_take supports at most 64 dimensions")

    var huge_bool = Noun(List[Bool]()).with_shape([0, Int.MAX, 2])
    assert_equal(Transpose.monad(huge_bool).dims(), [2, Int.MAX, 0])
    assert_equal(error_of[Guard](huge_bool), "numpy_take shape byte count overflows Int")
    var huge_int = Noun(List[Int]()).with_shape([0, Int.MAX])
    assert_equal(Transpose.monad(huge_int).dims(), [Int.MAX, 0])
    assert_equal(error_of[Guard](huge_int), "numpy_take shape byte count overflows Int")

    # Float64's retained positive really is a copying identity at this rank.
    var nan = UInt64(0xfff0000000000123)
    var real = Noun(List[Float64]([bitcast[DType.float64](nan), -0.0])).with_shape(dims)
    var mapped = numpy_positive(real)
    assert_equal(mapped.dims(), dims)
    assert_equal(bitcast[DType.uint64](mapped.float_values[0]), nan)
    assert_equal(bitcast[DType.uint64](mapped.float_values[1]), UInt64(0x8000000000000000))
    var huge_real = Noun(List[Float64]()).with_shape([0, Int.MAX])
    assert_equal(numpy_positive(huge_real).dims(), [0, Int.MAX])

    for source in [
        Noun(True), Noun(Int.MIN), Noun(-0.0), array.copy(), high.copy(),
        Noun(List[Int]([Int.MIN, Int.MAX])).with_shape(dims), real.copy(),
        huge_bool.copy(), huge_int.copy(), huge_real.copy(),
    ]:
        var shape = RealShape.monad(source)
        assert_true(shape.is_int() and shape.is_vector())
        assert_equal(shape.as_ints(), source.dims())
    assert_equal(numpy_positive(huge_int).dims(), huge_int.dims())
    assert_equal(real_shape_error(high), "")


def axis_error(axes: Noun, source: Noun) -> String:
    try:
        _ = Transpose.dyad(axes, source)
    except error:
        return String(error)
    return ""


def check_boundaries() raises:
    var raw = Noun(List[Int]([3, 4]))
    raw.bool_values.append(True)
    expect_error(raw, "malformed Int64 noun storage")
    var env = Session()
    env.assign("source", raw^)
    assert_equal(len(env.values[0].bool_values), 1)
    assert_equal(Guard.monad(env.lookup("source")).as_ints(), [2])

    assert_equal(RealShape.monad(env.lookup("source")).as_ints(), [2])

    var controls = Noun(List[Int]([0])).with_shape([1, 1])
    controls.float_values.append(1.25)
    assert_equal(error_of[Guard](controls), "malformed Int64 noun storage")
    assert_equal(real_shape_error(controls), "malformed Int64 noun storage")
    var source = Noun(List[Int]([3, 4]))
    assert_equal(Transpose.dyad(controls, source).dims(), [1, 2])

    var axes = Noun(List[Int]([0]))
    axes.bool_values.append(True)
    assert_equal(axis_error(axes, source), "malformed Int64 noun storage")
    # A different source dtype distinguishes the operand diagnostics.
    var bad_source = Noun(List[Bool]([True]))
    bad_source.float_values.append(2.0)
    assert_equal(axis_error(axes, bad_source), "malformed Bool noun storage")


def main() raises:
    check_malformed()
    check_valid()
    check_boundaries()
    print("transpose storage guard witness passed")
