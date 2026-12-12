"""Replay the exact rank-generic Mojj sentences; native transpose is oracle only."""
from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_true

from mojj import Noun, numpy_transpose
from mojj._session import Session, evaluate
from mojj.nouns import NounDType, shape_size


def _candidate(source: Noun, axes: Noun) raises -> Noun:
    # Only two input nouns. No host-computed strides, coordinates, or map.
    var env = Session()
    env.assign("source", source.copy())
    env.assign("axes", axes.copy())
    env.assign("sourceShape", evaluate["shape source"](env))
    env.assign("axisRange", evaluate["iota times insert shape sourceShape"](env))
    env.assign("normalAxes", evaluate["axes gather axisRange"](env))
    env.assign("axisCounts", evaluate["plus insert normalAxes (equal table) axisRange"](env))
    env.assign("checkedUnit", evaluate["(1 minus times insert 1 equal axisCounts) gather 1"](env))
    env.assign("sourceStrides", evaluate["behead times insert suffix (sourceShape append checkedUnit)"](env))
    env.assign("outShape", evaluate["normalAxes gather sourceShape"](env))
    env.assign("outStrides", evaluate["behead times insert suffix (outShape append 1)"](env))
    env.assign("sourceSteps", evaluate["normalAxes gather sourceStrides"](env))
    env.assign("sites", evaluate["iota times insert outShape"](env))
    env.assign("starts", evaluate["0 equal outStrides (residue table) sites"](env))
    env.assign("counts", evaluate["(plus insert prefix rank 1) starts"](env))
    env.assign("coordinates", evaluate["outShape residue (counts minus 1)"](env))
    env.assign("sourceIndices", evaluate["plus insert sourceSteps times coordinates"](env))
    env.assign("derived", evaluate["outShape reshape sourceIndices gather ravel source"](env))
    assert_equal(len(env.names), 17)  # 2 inputs + 14 intermediates + result.
    assert_true(env.lookup("normalAxes").is_int())
    assert_true(env.lookup("sourceStrides").is_int())
    assert_true(env.lookup("outStrides").is_int())
    assert_true(env.lookup("coordinates").is_int())
    assert_true(env.lookup("sourceIndices").is_int())
    return env.lookup("derived")


def _assert_same(actual: Noun, expected: Noun) raises:
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.length(), expected.length())
    for i in range(expected.length()):
        if expected.is_int():
            assert_equal(actual.at(i).as_int(), expected.at(i).as_int())
        elif expected.is_bool():
            assert_equal(actual.at(i).as_bool(), expected.at(i).as_bool())
        else:
            assert_equal(
                bitcast[DType.uint64](actual.at(i).as_float()),
                bitcast[DType.uint64](expected.at(i).as_float()),
            )


struct Stats:
    var shapes: Int
    var inputs: Int
    var comparisons: Int
    var empty_comparisons: Int
    var negative_comparisons: Int
    var atoms: Int
    var controls: Int
    var accepted_controls: Int
    var rejected_controls: Int

    def __init__(out self):
        self.shapes = 0
        self.inputs = 0
        self.comparisons = 0
        self.empty_comparisons = 0
        self.negative_comparisons = 0
        self.atoms = 0
        self.controls = 0
        self.accepted_controls = 0
        self.rejected_controls = 0


def _check(source: Noun, axes: List[Int], mut stats: Stats) raises:
    var actual = _candidate(source, Noun(axes.copy()))
    # The candidate has finished before the native oracle is evaluated.
    var expected = numpy_transpose(source, axes)
    _assert_same(actual, expected)
    assert_true(actual.dtype == source.dtype)
    assert_equal(actual.length(), source.length())
    if source.is_float64():
        # Independently check input-bit preservation, including the signalling
        # NaN. These fixtures have unique atom bits; no oracle shares this test.
        for i in range(source.length()):
            var bits = bitcast[DType.uint64](source.at(i).as_float())
            var occurrences = 0
            for j in range(actual.length()):
                if bitcast[DType.uint64](actual.at(j).as_float()) == bits:
                    occurrences += 1
            assert_equal(occurrences, 1)
    stats.comparisons += 1
    stats.atoms += source.length()
    if source.length() == 0:
        stats.empty_comparisons += 1
    for axis in axes:
        if axis < 0:
            stats.negative_comparisons += 1
            break


def _permutations(source: Noun, mut axes: List[Int], start: Int, mut stats: Stats) raises:
    if start == len(axes):
        _check(source, axes, stats)
        if len(axes) > 0:
            var negative = List[Int]()
            var mixed = List[Int]()
            for i in range(len(axes)):
                negative.append(axes[i] - len(axes))
                mixed.append(axes[i] - len(axes) if i % 2 == 0 else axes[i])
            _check(source, negative, stats)
            if len(axes) > 1:
                _check(source, mixed, stats)
        return
    for i in range(start, len(axes)):
        var saved = axes[start]
        axes[start] = axes[i]
        axes[i] = saved
        _permutations(source, axes, start + 1, stats)
        saved = axes[start]
        axes[start] = axes[i]
        axes[i] = saved


def _source(dims: List[Int], dtype: NounDType) raises -> Noun:
    var size = shape_size(dims)
    var ints = List[Int]()
    var floats = List[Float64]()
    var bools = List[Bool]()
    var extreme = List[Int]([Int.MIN, Int.MAX, 9007199254740993, -9007199254740993])
    var special = List[UInt64]([
        UInt64(0x8000000000000000), UInt64(0x0000000000000000),
        UInt64(0x7ff0000000000000), UInt64(0xfff0000000000000),
        UInt64(0x7ff8000000005678), UInt64(0xfff8000000001234),
        UInt64(0x7ff0000000001234), UInt64(0x0000000000000001),
    ])
    for i in range(size):
        ints.append(extreme[i] if i < len(extreme) else i * 7 - 19)
        floats.append(bitcast[DType.float64](special[i]) if i < len(special) else Float64(i) + 0.5)
        bools.append(i % 5 == 0 or i % 7 == 2)
    if dtype == NounDType.INT:
        return Noun(ints^).with_shape(dims)
    if dtype == NounDType.FLOAT64:
        return Noun(floats^).with_shape(dims)
    assert_true(dtype == NounDType.BOOL)
    return Noun(bools^).with_shape(dims)


def _shape(dims: List[Int], mut stats: Stats) raises:
    stats.shapes += 1
    for dtype in List[NounDType]([NounDType.INT, NounDType.FLOAT64, NounDType.BOOL]):
        var source = _source(dims, dtype)
        var axes = List[Int]()
        for axis in range(len(dims)):
            axes.append(axis)
        stats.inputs += 1
        _permutations(source, axes, 0, stats)


def _grid(mut dims: List[Int], rank: Int, bound: Int, mut stats: Stats) raises:
    if len(dims) == rank:
        _shape(dims, stats)
        return
    for extent in range(bound):
        dims.append(extent)
        _grid(dims, rank, bound, stats)
        _ = dims.pop()


def _control(source: Noun, axes: List[Int], mut stats: Stats) raises:
    var actual = Noun(0)
    var candidate_ok = False
    var candidate_error = String()
    try:
        actual = _candidate(source, Noun(axes.copy()))
        candidate_ok = True
    except e:
        candidate_error = String(e)
    var expected = Noun(0)
    var oracle_ok = False
    try:
        expected = numpy_transpose(source, axes)
        oracle_ok = True
    except:
        pass
    if candidate_ok != oracle_ok:
        print("Control mismatch: shape", source.dims(), "; axes", axes, "; candidate error:", candidate_error)
    assert_equal(candidate_ok, oracle_ok)
    stats.controls += 1
    if oracle_ok:
        _assert_same(actual, expected)
        stats.accepted_controls += 1
    else:
        stats.rejected_controls += 1


def _controls(source: Noun, mut axes: List[Int], mut stats: Stats) raises:
    # All lengths 0..r+1, values -r-1..r: includes both range boundaries,
    # incomplete/overlong lists, duplicates, and every signed permutation.
    _control(source, axes, stats)
    if len(axes) == source.rank + 1:
        return
    for axis in range(-source.rank - 1, source.rank + 1):
        axes.append(axis)
        _controls(source, axes, stats)
        _ = axes.pop()


def main() raises:
    var stats = Stats()
    for rank in range(4):
        var dims = List[Int]()
        for axis in range(rank):
            dims.append(axis + 2)
        for dtype in List[NounDType]([NounDType.INT, NounDType.FLOAT64, NounDType.BOOL]):
            var axes = List[Int]()
            _controls(_source(dims, dtype), axes, stats)
            if rank > 0:
                var empty_dims = dims.copy()
                empty_dims[0] = 0
                _controls(_source(empty_dims, dtype), axes, stats)
    for rank in range(5):
        var dims = List[Int]()
        # Ranks 0..3: every extent 0..3. Rank 4: every extent 0..2.
        _grid(dims, rank, 4 if rank < 4 else 3, stats)
    # Nontrivial asymmetric and higher-rank fixtures, with every permutation.
    _shape([2, 3, 4, 5], stats)
    _shape([2, 1, 3, 1, 2], stats)
    _shape([1, 1, 1, 1, 1], stats)
    _shape([2, 1, 1, 2, 1, 1], stats)
    _shape([1, 1, 1, 1, 1, 1], stats)
    for rank in range(5, 7):
        for empty_axis in range(rank):
            var dims = List[Int](length=rank, fill=2)
            dims[empty_axis] = 0
            _shape(dims, stats)
    # Rank 16 demonstrates that the sentence is not an unrolled rank-6 body.
    # Enumerating 16! permutations is unnecessary: use reverse and a rotation.
    for dtype in List[NounDType]([NounDType.INT, NounDType.FLOAT64, NounDType.BOOL]):
        var dims = List[Int](length=16, fill=1)
        dims[0] = 2
        dims[7] = 3
        dims[15] = 2
        var source = _source(dims, dtype)
        var reverse = List[Int]()
        var rotation = List[Int]()
        for axis in range(16):
            reverse.append(15 - axis)
            rotation.append((axis + 7) % 16 - 16)
        _check(source, reverse, stats)
        _check(source, rotation, stats)
        dims[8] = 0
        _check(_source(dims, dtype), rotation, stats)
    assert_equal(stats.shapes, 182)
    assert_equal(stats.inputs, 546)
    assert_equal(stats.comparisons, 80892)
    assert_equal(stats.empty_comparisons, 60453)
    assert_equal(stats.negative_comparisons, 53922)
    assert_equal(stats.atoms, 102279)
    assert_equal(stats.controls, 29775)
    assert_equal(stats.accepted_controls, 351)
    assert_equal(stats.rejected_controls, 29424)
    print("Verified shapes:", stats.shapes, "; typed inputs in exhaustive-permutation sweep:", stats.inputs)
    print("Comparisons:", stats.comparisons, "; empty:", stats.empty_comparisons, "; with negative axes:", stats.negative_comparisons)
    print("Complete atoms checked:", stats.atoms, "; Float64 equality and input preservation are bitwise")
    print("Control sweep:", stats.controls, "; both accept:", stats.accepted_controls, "; both reject:", stats.rejected_controls)
    print("Same candidate for ranks 0..6 and 16; strides, coordinates, and gather indices are Int64")
