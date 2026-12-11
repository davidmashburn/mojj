"""Python-free tests for typed NumPy take, including zero-byte shapes."""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Expr, Noun, NumpyTakeMode, numpy_take
from mojj import numpy_argsort, numpy_sort, numpy_take_along_axis
from mojj.numpy_take import _TakeReader
from mojj.numpy_take_along_axis import _AlongAxisPlan
from _checks import check


def vector(var values: List[Float64]) -> Noun:
    return Noun.from_owned_float64(values^)


def exact(name: String, result: Noun, expected: Noun) raises:
    check(name, result, expected, List[Float64](length=expected.length(), fill=0.))


def borrowed_readers() raises:
    var values = List[Float64]([10., 20., 30.])
    var positions = List[Int]([0, -1])
    # Untracked pointers model the Python descriptor boundary. Both owners
    # remain live while the shared readers are used below.
    var data = Pointer[Float64, MutUntrackedOrigin](unsafe_from_address=Int(UInt(values.unsafe_ptr())))
    var indices = Pointer[Int, MutUntrackedOrigin](unsafe_from_address=Int(UInt(positions.unsafe_ptr())))
    var source = _TakeReader(Float64(0), data, len(values))
    var index_reader = _TakeReader(0, indices, len(positions))
    var plan = _AlongAxisPlan([3], [2], -1, 8)
    assert_equal(plan.gather(source, index_reader, Float64(0)), [10., 30.])
    # Constructing a reader/plan cannot freeze a previous index validation.
    # Every fetched value must be checked before source-offset arithmetic.
    for bad in [3, -4, (1 << 53) + 1, -((1 << 53) + 1), Int.MIN, Int.MAX]:
        positions[1] = bad
        with assert_raises(contains="index " + String(bad) + " out of bounds"):
            _ = plan.gather(source, index_reader, Float64(0))
    positions[1] = -3
    values[0] = 17.
    assert_equal(plan.gather(source, index_reader, Float64(0)), [17., 17.])
    var no_data: Optional[Pointer[Float64, ImmutAnyOrigin]] = None
    var no_indices: Optional[Pointer[Int, ImmutAnyOrigin]] = None
    var empty = _AlongAxisPlan([0, 0], [1, 1], -1, 8)
    assert_equal(empty.dims, [0, 1])
    assert_equal(empty.gather(_TakeReader(Float64(0), no_data), _TakeReader(Int.MAX, no_indices), Float64(0)), [])


def main() raises:
    borrowed_readers()
    var a = vector([0., 1., 10., 11., 20., 21., 100., 101., 110., 111., 120., 121.])
    a.set_shape([2, 3, 2])
    var indices = Noun(List[Int]([-1, 0, 1, 1])).with_shape([2, 2])
    # Each source cell encodes its coordinates as 100*i + 10*j + k.
    var wanted = vector([20., 21., 0., 1., 10., 11., 10., 11.,
                         120., 121., 100., 101., 110., 111., 110., 111.])
    exact("insert index dimensions", numpy_take(a, indices, -2), wanted.with_shape([2, 2, 2, 2]))
    exact("remove selected axis", numpy_take(a, Noun(-1), 1),
          vector([20., 21., 120., 121.]).with_shape([2, 2]))
    exact("flatten", numpy_take(a, indices), vector([121., 0., 1., 1.]).with_shape([2, 2]))
    exact("scalar index", numpy_take(a, Noun(-12)), Noun(0.))
    exact("scalar data", numpy_take(Noun(3.), Noun(List[Int]([-1, 0])), -1), vector([3., 3.]))

    var three = vector([-0., 5., 1.])
    var ends = Noun(List[Int]([Int.MIN, -4, -3, -2, -1, 0, 2, 3, 4, Int.MAX]))
    # 2^63 mod 3 = 2, so Int.MIN and Int.MAX both select index 1 under WRAP.
    exact("wrap", numpy_take(three, ends, mode=NumpyTakeMode.WRAP),
          vector([5., 1., -0., 5., 1., -0., 1., -0., 5., 5.]))
    exact("clip", numpy_take(three, ends, mode=NumpyTakeMode.CLIP),
          vector([-0., -0., -0., -0., -0., -0., 1., 1., 1., 1.]))
    for bad in [Int.MIN, -4, 3, Int.MAX]:
        with assert_raises(contains="out of bounds"):
            _ = numpy_take(three, Noun(bad))
    var snan = UInt64(0xfff0000000000001)
    var sample = Noun(bitcast[DType.float64](snan))
    var copied = numpy_take(sample, Noun(-1), 0)
    assert_true(bitcast[DType.uint64](copied.float_value) == snan)

    var empty = vector([]).with_shape([2, 0, 3])
    var no_indices = Noun(List[Int]()).with_shape([0, 2])
    for mode in [NumpyTakeMode.RAISE, NumpyTakeMode.WRAP, NumpyTakeMode.CLIP]:
        exact("empty indices", numpy_take(empty, no_indices, 1, mode=mode),
              vector([]).with_shape([2, 0, 2, 3]))
        exact("empty prefix", numpy_take(empty, Noun(99), 2, mode=mode),
              vector([]).with_shape([2, 0]))
        with assert_raises(contains="non-empty take"):
            _ = numpy_take(empty, Noun(0), 1, mode=mode)
    with assert_raises(contains="out of bounds"):
        _ = numpy_take(empty, Noun(99), 0)
    exact("zero width", numpy_take(empty, Noun(-2), 0), vector([]).with_shape([0, 3]))
    var twice_empty = vector([]).with_shape([0, 0])
    for mode in [NumpyTakeMode.WRAP, NumpyTakeMode.CLIP]:
        exact("empty selected and trailing axis", numpy_take(twice_empty, Noun(7), 0, mode=mode),
              vector([]))
    with assert_raises(contains="out of bounds"):
        _ = numpy_take(twice_empty, Noun(0), 0)

    # Zero axes cannot hide an overflowing byte stride. Each input fits the
    # pinned oracle separately, but the requested output shape does not.
    var huge_data = vector([]).with_shape([0, 1 << 59])
    with assert_raises(contains="shape byte count overflows"):
        _ = numpy_take(huge_data, Noun(List[Int]([0, 0])), 0)
    var wide = vector([]).with_shape([1 << 58, 0])
    with assert_raises(contains="shape byte count overflows"):
        _ = numpy_take(wide, Noun(List[Int]()).with_shape([0, 8]), 1)
    var beyond = vector([]).with_shape([Int.MAX, 0])
    with assert_raises(contains="shape byte count overflows"):
        _ = numpy_take(beyond, no_indices)
    var full_rank = vector([1.]).with_shape(List[Int](length=64, fill=1))
    exact("64 dimensions", numpy_take(full_rank, Noun(List[Int]([0])), -1), full_rank)
    with assert_raises(contains="at most 64 dimensions"):
        _ = numpy_take(full_rank, Noun(List[Int]([0])).with_shape([1, 1]), -1)

    for bad_axis in [-4, 3, Int.MIN, Int.MAX]:
        with assert_raises(contains="axis out of range"):
            _ = numpy_take(a, Noun(0), bad_axis)
    with assert_raises(contains="unknown NumPy take mode"):
        _ = numpy_take(a, Noun(0), mode=NumpyTakeMode(99))
    assert_equal(numpy_take(Noun(Int.MIN), Noun(0)).int_value, Int.MIN)
    var ints = Noun(List[Int]([Int.MAX, Int.MIN, 0]))
    var gathered = numpy_take(ints, Noun(List[Int]([-2, 0])))
    assert_true(gathered.is_int())
    assert_equal(gathered.int_values, [Int.MIN, Int.MAX])
    gathered.int_values[0] = 19
    assert_equal(ints.int_values[1], Int.MIN)
    var flags = Noun(List[Bool]([True, False, True, False])).with_shape([2, 2])
    var selected = numpy_take(flags, Noun(1), axis=0)
    assert_true(selected.is_bool())
    assert_equal(selected.bool_values, [True, False])
    var expanded = numpy_take(Noun(True), Noun(List[Int]([0, 0])).with_shape([1, 2]))
    assert_equal(expanded.dims(), [1, 2])
    assert_equal(expanded.bool_values, [True, True])
    var wide_bool = Noun(List[Bool]()).with_shape([0, Int.MAX])
    assert_equal(numpy_take(wide_bool, Noun(List[Int]()), 0).dims(), [0, Int.MAX])
    with assert_raises(contains="shape byte count overflows"):
        _ = numpy_take(wide_bool, Noun(List[Int]()).with_shape([0, 2]), 0)
    with assert_raises(contains="requires an Int64"):
        _ = numpy_take(a, Noun(True))
    indices.float_values.append(0.)
    with assert_raises(contains="malformed Int64 noun storage"):
        _ = numpy_take(a, indices)

    # Each row uses its own ordering. Selection keeps complete Float64 bits.
    var payload = bitcast[DType.float64](UInt64(0x7ff0000000000059))
    var matrix = vector([payload, -0., 5., 0., -2., -0.]).with_shape([2, 3])
    for along in [-1, 0]:
        var sorted_copy = numpy_take_along_axis(matrix, numpy_argsort(matrix, along), along)
        exact("argsort then gather", sorted_copy, numpy_sort(matrix, along))
    var lanes = Noun(List[Int]([5, 7, 11, 13])).with_shape([2, 1, 2])
    var subs = Noun(List[Int]([1, -2, -1])).with_shape([1, 3, 1])
    var per_lane = numpy_take_along_axis(lanes, subs)
    assert_equal(per_lane.dims(), [2, 3, 1])
    assert_equal(per_lane.int_values, [7, 5, 7, 13, 11, 13])
    var phrase_lane = Expr["numpy.take_along_axis"].dyad(lanes, subs)
    assert_equal(phrase_lane.dims(), per_lane.dims())
    assert_equal(phrase_lane.int_values, [7, 5, 7, 13, 11, 13])
    per_lane.int_values[0] = -17
    assert_equal(lanes.int_values, [5, 7, 11, 13])
    var deep = List[Int](length=64, fill=1)
    var deepest = numpy_take_along_axis(Noun(True).with_shape(deep), Noun(0).with_shape(deep))
    assert_equal(deepest.dims(), deep)
    assert_true(deepest.bool_values[0])
    deep.append(1)
    with assert_raises(contains="at most 64"):
        _ = numpy_take_along_axis(Noun(True).with_shape(deep), Noun(0).with_shape(deep))
    with assert_raises(contains="broadcast"):
        _ = numpy_take_along_axis(lanes, Noun(List[Int]([1, 0, 1])).with_shape([3, 1, 1]))
    with assert_raises(contains="out of bounds"):
        _ = numpy_take_along_axis(lanes, Noun(Int.MIN).with_shape([1, 1, 1]))
    var no_rows = vector([]).with_shape([0, 0])
    var skip_bad = numpy_take_along_axis(no_rows, Noun(Int.MAX).with_shape([1, 1]))
    assert_equal(skip_bad.dims(), [0, 1])
    var huge_shape = vector([]).with_shape([0, 1 << 60])
    with assert_raises(contains="byte count"):
        _ = numpy_take_along_axis(huge_shape, Noun(0).with_shape([1, 1]))

    assert_equal(Expr["numpy.take_along_axis"].describe(), "numpy.take_along_axis")
    assert_equal(Expr["numpy.take_along_axis axis 0"].describe(), "numpy.take_along_axis axis 0")
    assert_equal(Expr["numpy.take_along_axis axis _1"].describe(), "numpy.take_along_axis axis _1")
    exact("phrase argsort gather default axis",
        Expr["numpy.take_along_axis"].dyad(matrix, numpy_argsort(matrix)),
        numpy_sort(matrix))
    exact("phrase argsort gather axis 0",
        Expr["numpy.take_along_axis axis 0"].dyad(matrix, numpy_argsort(matrix, 0)),
        numpy_sort(matrix, 0))
    exact("hook gathers by its own column permutation",
        Expr["(numpy.take_along_axis axis 0) (numpy.argsort axis 0)"].monad(matrix),
        numpy_sort(matrix, 0))
    var bool_indices = Noun(List[Int]([-1, -1, 0, 0])).with_shape([2, 2])
    var gathered_flags = Expr["numpy.take_along_axis axis _1"].dyad(flags, bool_indices)
    assert_true(gathered_flags.is_bool())
    assert_equal(gathered_flags.bool_values, [False, False, True, True])
    assert_equal(Expr["numpy.take_along_axis"].dyad(no_rows, Noun(Int.MAX).with_shape([1, 1])).dims(), [0, 1])
    with assert_raises(contains="out of bounds"):
        _ = Expr["numpy.take_along_axis"].dyad(lanes, Noun((1 << 53) + 1).with_shape([1, 1, 1]))
    with assert_raises(contains="equal input and index ranks"):
        _ = Expr["numpy.take_along_axis"].dyad(matrix, Noun(List[Int]([0])))
    var phrase_copy = Expr["numpy.take_along_axis"].dyad(lanes, subs)
    phrase_copy.int_values[0] = -99
    assert_equal(lanes.int_values[0], 5)
    with assert_raises(contains="requires two arguments"):
        _ = Expr["numpy.take_along_axis"].monad(matrix)
    with assert_raises(contains="two arguments"):
        _ = Expr["numpy.take_along_axis axis 0"].monad(matrix)
    with assert_raises(contains="broadcast"):
        _ = Expr["numpy.take_along_axis"].dyad(lanes, Noun(List[Int]([1, 0, 1])).with_shape([3, 1, 1]))
    with assert_raises(contains="requires an Int64"):
        _ = Expr["numpy.take_along_axis"].dyad(matrix, Noun(True))
    comptime assert Expr["numpy.take_along_axis axis 0"].ast.error == ""

    var phrase_matrix = vector([1., 2., 3., 4., 5., 6.]).with_shape([2, 3])
    var phrase_indices = Noun(List[Int]([-1, 0]))
    var phrase = Expr["numpy.take"].dyad(phrase_matrix, phrase_indices)
    exact("phrase flatten", phrase, numpy_take(phrase_matrix, phrase_indices))
    assert_equal(phrase.float_values, [6., 1.])
    assert_equal(numpy_take(phrase_matrix, phrase_indices, 0).float_values[0], 4.)
    assert_equal(phrase.float_values[0], 6.)
    with assert_raises(contains="out of bounds"):
        _ = Expr["numpy.take"].dyad(phrase_matrix, Noun(6))
    with assert_raises(contains="requires an Int64"):
        _ = Expr["numpy.take"].dyad(phrase_matrix, Noun(True))
    var isolated = Expr["numpy.take"].dyad(phrase_matrix, phrase_indices)
    isolated.float_values[0] = 99.
    assert_equal(phrase_matrix.float_values[5], 6.)
    assert_equal(Expr["numpy.take"].describe(), "numpy.take")
    with assert_raises(contains="requires two arguments"):
        _ = Expr["numpy.take"].monad(phrase_matrix)
    comptime assert Expr["numpy.take axis 0"].ast.error != ""
