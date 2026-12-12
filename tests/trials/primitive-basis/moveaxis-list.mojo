"""Replay staged simultaneous axis-list moves; see moveaxis-list.md."""
from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true

from mojj import Noun, numpy_moveaxis
from mojj._session import Session, evaluate
from mojj.nouns import NounDType, shape_size


def _candidate(source: Noun, sources: Noun, destinations: Noun) raises -> Session:
    # The only inputs: data and two signed axis vectors. All intermediates are
    # evaluated Mojj sentences, identical to every body in moveaxis-list.mojj.
    var env = Session()
    env.assign("source", source.copy())
    env.assign("sources", sources.copy())
    env.assign("destinations", destinations.copy())
    env.assign("axisRange", evaluate["iota shape shape source"](env))
    env.assign("normalSources", evaluate["sources gather axisRange"](env))
    env.assign("normalDestinations", evaluate["destinations gather axisRange"](env))
    env.assign("sourceCounts", evaluate["plus insert normalSources (equal table) axisRange"](env))
    env.assign("destinationCounts", evaluate["plus insert normalDestinations (equal table) axisRange"](env))
    env.assign("controlsOK", evaluate["(times insert (sourceCounts append destinationCounts) less_equal 1) times (times insert (shape sources) equal shape destinations)"](env))
    env.assign("checkedAxes", evaluate["axisRange plus (1 minus controlsOK) gather 0"](env))
    env.assign("unmovedAxes", evaluate["(0 equal sourceCounts) copy axisRange"](env))
    env.assign("freePlaces", evaluate["(0 equal destinationCounts) copy axisRange"](env))
    env.assign("placedAxes", evaluate["normalSources append unmovedAxes"](env))
    env.assign("places", evaluate["normalDestinations append freePlaces"](env))
    env.assign("axisOrder", evaluate["plus insert placedAxes times places (equal table) checkedAxes"](env))
    env.assign("derived", evaluate["axisOrder transpose source"](env))
    return env^


def _assert_same(actual: Noun, expected: Noun) raises:
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.rank, expected.rank)
    assert_equal(actual.dims(), expected.dims())
    assert_equal(actual.length(), expected.length())
    assert_equal(actual.int_values, expected.int_values)
    assert_equal(actual.bool_values, expected.bool_values)
    assert_equal(len(actual.float_values), len(expected.float_values))
    for i in range(expected.length()):
        if expected.is_int():
            assert_equal(actual.at(i).as_int(), expected.at(i).as_int())
        elif expected.is_bool():
            assert_equal(actual.at(i).as_bool(), expected.at(i).as_bool())
        else:
            assert_equal(bitcast[DType.uint64](actual.at(i).as_float()), bitcast[DType.uint64](expected.at(i).as_float()))


def _source(dims: List[Int], dtype: NounDType) raises -> Noun:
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
    for i in range(shape_size(dims)):
        ints.append(extreme[i] if i < len(extreme) else i * 7 - 19)
        floats.append(bitcast[DType.float64](special[i]) if i < len(special) else Float64(i) + 0.5)
        bools.append(i % 5 == 0 or i % 7 == 2)
    if dtype == NounDType.INT:
        return Noun(ints^).with_shape(dims)
    if dtype == NounDType.FLOAT64:
        return Noun(floats^).with_shape(dims)
    return Noun(bools^).with_shape(dims)


def _normal(axes: List[Int], rank: Int) -> List[Int]:
    var result = List[Int]()
    for axis in axes:
        result.append(axis if axis >= 0 else rank + axis)
    return result^


def _contains(axes: List[Int], axis: Int) -> Bool:
    for item in axes:
        if item == axis:
            return True
    return False


def _order_oracle(rank: Int, sources: List[Int], destinations: List[Int]) -> List[Int]:
    # Independent remove/insert model: start with unmoved axes, then insert the
    # moved ones in ascending destination order. Production scatters into holes;
    # the candidate uses weighted equality columns. Neither builds this oracle.
    var src = _normal(sources, rank)
    var dst = _normal(destinations, rank)
    var order = List[Int]()
    for axis in range(rank):
        if not _contains(src, axis):
            order.append(axis)
    for position in range(rank):
        for i in range(len(dst)):
            if dst[i] == position:
                var extended = List[Int]()
                for j in range(len(order) + 1):
                    if j == position:
                        extended.append(src[i])
                    else:
                        extended.append(order[j if j < position else j - 1])
                order = extended^
    return order^


def _coordinate_oracle(source: Noun, order: List[Int]) raises -> Noun:
    # Decode OUTPUT coordinates, re-encode SOURCE coordinates. No transpose,
    # gather, equality table, replication or call to the typed target.
    var dims = source.dims()
    var output_dims = List[Int]()
    for axis in order:
        output_dims.append(dims[axis])
    var coords = List[Int](length=source.rank, fill=0)
    var ints = List[Int]()
    var floats = List[Float64]()
    var bools = List[Bool]()
    for flat in range(source.length()):
        var remaining = flat
        for position in range(source.rank - 1, -1, -1):
            var axis = order[position]
            coords[axis] = remaining % dims[axis]
            remaining //= dims[axis]
        var source_flat = 0
        for axis in range(source.rank):
            source_flat = source_flat * dims[axis] + coords[axis]
        if source.is_int():
            ints.append(source.at(source_flat).as_int())
        elif source.is_float64():
            floats.append(source.at(source_flat).as_float())
        else:
            bools.append(source.at(source_flat).as_bool())
    if source.is_int():
        return Noun(ints^).with_shape(output_dims)
    if source.is_float64():
        return Noun(floats^).with_shape(output_dims)
    return Noun(bools^).with_shape(output_dims)


struct Stats:
    var inputs: Int
    var cases: Int
    var empty: Int
    var no_moves: Int
    var simultaneous: Int
    var several_unmoved: Int
    var signed: Int
    var atoms: Int
    var rejected: Int

    def __init__(out self):
        self.inputs = 0
        self.cases = 0
        self.empty = 0
        self.no_moves = 0
        self.simultaneous = 0
        self.several_unmoved = 0
        self.signed = 0
        self.atoms = 0
        self.rejected = 0


def _check(source: Noun, sources: List[Int], destinations: List[Int], mut stats: Stats) raises:
    var original = source.copy()
    var src = Noun(sources.copy())
    var dst = Noun(destinations.copy())
    # Run the candidate before constructing either reference permutation.
    var env = _candidate(source, src, dst)
    var actual = env.lookup("derived")
    var order = _order_oracle(source.rank, sources, destinations)
    assert_equal(len(env.names), 16)  # Three inputs plus thirteen stages.
    assert_true(env.lookup("normalSources").is_int())
    assert_true(env.lookup("normalDestinations").is_int())
    assert_equal(env.lookup("normalSources").dims(), List[Int]([len(sources)]))
    assert_equal(env.lookup("normalDestinations").dims(), List[Int]([len(destinations)]))
    assert_equal(env.lookup("normalSources").int_values, _normal(sources, source.rank))
    assert_equal(env.lookup("normalDestinations").int_values, _normal(destinations, source.rank))
    for name in List[String](["axisRange", "checkedAxes", "placedAxes", "places"]):
        var axes = env.lookup(name)
        assert_true(axes.is_int())
        assert_equal(axes.dims(), List[Int]([source.rank]))
    for name in List[String](["unmovedAxes", "freePlaces"]):
        var axes = env.lookup(name)
        assert_true(axes.is_int())
        assert_equal(axes.dims(), List[Int]([source.rank - len(sources)]))
    var actual_order = env.lookup("axisOrder")
    assert_true(actual_order.is_int())
    assert_equal(actual_order.dims(), List[Int]([source.rank]))
    assert_equal(actual_order.int_values, order)
    _assert_same(actual, numpy_moveaxis(source, sources, destinations))
    _assert_same(actual, _coordinate_oracle(source, order))
    # Simultaneous inverse, including negative control representations.
    var inverse = _candidate(actual, dst, src)
    _assert_same(inverse.lookup("derived"), source)
    _assert_same(source, original)
    assert_equal(src.int_values, sources)
    assert_equal(dst.int_values, destinations)
    stats.cases += 1
    stats.atoms += source.length()
    stats.empty += Int(source.length() == 0)
    stats.no_moves += Int(len(sources) == 0)
    stats.simultaneous += Int(len(sources) >= 2)
    stats.several_unmoved += Int(len(sources) >= 2 and source.rank - len(sources) >= 2)
    var has_negative = False
    for axis in sources:
        has_negative = has_negative or axis < 0
    for axis in destinations:
        has_negative = has_negative or axis < 0
    stats.signed += Int(has_negative)


def _tuples(rank: Int, length: Int) -> List[List[Int]]:
    # Host enumeration supplies CONTROLS only, never a candidate order.
    var count = 1
    for _ in range(length):
        count *= rank
    var result = List[List[Int]]()
    for code in range(count):
        var axes = List[Int]()
        var remaining = code
        var distinct = True
        for _ in range(length):
            var axis = remaining % rank
            remaining //= rank
            distinct = distinct and not _contains(axes, axis)
            axes.append(axis)
        if distinct:
            result.append(axes^)
    return result^


def _signed(axes: List[Int], rank: Int, mask: Int) -> List[Int]:
    var result = List[Int]()
    for i in range(len(axes)):
        result.append(axes[i] - rank if mask & (1 << i) else axes[i])
    return result^


def _all_controls(source: Noun, all_signs: Bool, mut stats: Stats) raises:
    stats.inputs += 1
    for length in range(source.rank + 1):
        var controls = _tuples(source.rank, length)
        for src in controls:
            for dst in controls:
                var signs = (1 << (2 * length)) if all_signs else (3 if length else 1)
                for variant in range(signs):
                    var mask = variant
                    if not all_signs:
                        mask = 0
                        if variant == 1:
                            mask = (1 << (2 * length)) - 1
                        elif variant == 2:
                            for i in range(2 * length):
                                if i % 2 == 0:
                                    mask |= 1 << i
                    _check(source, _signed(src, source.rank, mask), _signed(dst, source.rank, mask >> length), stats)


def _grid(mut dims: List[Int], rank: Int, mut stats: Stats) raises:
    if len(dims) == rank:
        for dtype in List[NounDType]([NounDType.INT, NounDType.FLOAT64, NounDType.BOOL]):
            _all_controls(_source(dims, dtype), False, stats)
        return
    for extent in range(3):
        dims.append(extent)
        _grid(dims, rank, stats)
        _ = dims.pop()


def _reject(source: Noun, src: List[Int], dst: List[Int], message: String, mut stats: Stats) raises:
    with assert_raises(contains="gather index out of range"):
        _ = _candidate(source, Noun(src.copy()), Noun(dst.copy()))
    with assert_raises(contains=message):
        _ = numpy_moveaxis(source, src, dst)
    stats.rejected += 1


def _invalid(source: Noun, mut stats: Stats) raises:
    var r = source.rank
    _reject(source, List[Int](), [0], "lengths must match", stats)
    _reject(source, [0], List[Int](), "lengths must match", stats)
    for bad in [r, -r - 1, Int.MIN, Int.MAX]:
        _reject(source, [bad], [0], "axis out of range", stats)
        _reject(source, [0], [bad], "axis out of range", stats)
        if r >= 2:
            # An invalid later entry cannot be hidden by a valid first entry.
            _reject(source, [0, bad], [0, 1], "axis out of range", stats)
            _reject(source, [0, 1], [0, bad], "axis out of range", stats)
    if r >= 2:
        _reject(source, [0, 0], [0, 1], "axes must be distinct", stats)
        _reject(source, [0, 1], [0, 0], "axes must be distinct", stats)
        _reject(source, [0, 0], [0, 0], "axes must be distinct", stats)
        _reject(source, [0, -r], [0, 1], "axes must be distinct", stats)
        _reject(source, [0, 1], [0, -r], "axes must be distinct", stats)
        _reject(source, [0, -r], [0, -r], "axes must be distinct", stats)
        _reject(source, [1, 1], [1, 1], "axes must be distinct", stats)
        _reject(source, [0], [0, 1], "lengths must match", stats)
        _reject(source, [0, 1], [0], "lengths must match", stats)
        _reject(source, [0, 1, 0], [0, 1, 0], "axes must be distinct", stats)
    elif r == 1:
        _reject(source, [0, 0], [0, 0], "axes must be distinct", stats)
        _reject(source, [0, -1], [0, -1], "axes must be distinct", stats)


def _witness(rank: Int, src: List[Int], dst: List[Int], expected: List[Int], mut stats: Stats) raises:
    assert_equal(_order_oracle(rank, src, dst), expected)
    var dims = List[Int](length=rank, fill=2)
    for dtype in List[NounDType]([NounDType.INT, NounDType.FLOAT64, NounDType.BOOL]):
        var source = _source(dims, dtype)
        stats.inputs += 1
        _check(source, src, dst, stats)
        var env = _candidate(source, Noun(src.copy()), Noun(dst.copy()))
        assert_equal(env.lookup("axisOrder").int_values, expected)
        # Pair-list reordering must not change a simultaneous placement.
        var reverse_src = List[Int]()
        var reverse_dst = List[Int]()
        for i in range(len(src) - 1, -1, -1):
            reverse_src.append(src[i])
            reverse_dst.append(dst[i])
        _check(source, reverse_src, reverse_dst, stats)


def _admission_differences() raises:
    var empty = Noun(List[Float64]()).with_shape([0, 1 << 60])
    var env = _candidate(empty, Noun(List[Int]([0, 1])), Noun(List[Int]([1, 0])))
    _assert_same(env.lookup("derived"), Noun(List[Float64]()).with_shape([1 << 60, 0]))
    with assert_raises(contains="shape byte count overflows Int"):
        _ = numpy_moveaxis(empty, List[Int]([0, 1]), List[Int]([1, 0]))
    var singleton = Noun(List[Int]([42])).with_shape(List[Int](length=65, fill=1))
    env = _candidate(singleton, Noun(List[Int]([0, 64])), Noun(List[Int]([64, 0])))
    _assert_same(env.lookup("derived"), singleton)
    assert_equal(env.lookup("axisOrder").int_values, _order_oracle(65, [0, 64], [64, 0]))
    with assert_raises(contains="supports at most 64 dimensions"):
        _ = numpy_moveaxis(singleton, List[Int]([0, 64]), List[Int]([64, 0]))
    print("Confirmed two shape-admission differences outside the equivalence grid")


def main() raises:
    var stats = Stats()
    var dims = List[Int]()
    for rank in range(4):
        _grid(dims, rank, stats)
    for shape in List[List[Int]]([List[Int]([2, 3, 2, 3]), List[Int]([2, 0, 3, 1]), List[Int]([1, 1, 1, 1])]):
        for dtype in List[NounDType]([NounDType.INT, NounDType.FLOAT64, NounDType.BOOL]):
            _all_controls(_source(shape, dtype), False, stats)
    for dtype in List[NounDType]([NounDType.INT, NounDType.FLOAT64, NounDType.BOOL]):
        _all_controls(_source([2, 3, 4], dtype), True, stats)
        for rank in range(5):
            _invalid(_source(List[Int](length=rank, fill=2), dtype), stats)
            if rank:
                _invalid(_source(List[Int](length=rank, fill=0), dtype), stats)
    # Explicit nontrivial expectations, including >=2 unmoved axes and unsorted
    # destination lists. Repeating single-axis moves gives different orders.
    _witness(4, [0, 1], [2, 3], [2, 3, 0, 1], stats)
    _witness(5, [3, 0], [0, 3], [3, 1, 2, 0, 4], stats)
    _witness(6, [0, 4], [2, 0], [4, 1, 0, 2, 3, 5], stats)
    _witness(6, [-2, 1], [1, -2], [0, 4, 2, 3, 1, 5], stats)
    _witness(5, [4, 0, 2], [1, 3, 0], [2, 4, 1, 0, 3], stats)
    _admission_differences()
    assert_equal(stats.cases, 64692)
    assert_equal(stats.inputs, 147)
    assert_equal(stats.empty, 26106)
    assert_equal(stats.no_moves, 132)
    assert_equal(stats.simultaneous, 61482)
    assert_equal(stats.several_unmoved, 3918)
    assert_equal(stats.signed, 45699)
    assert_equal(stats.atoms, 668757)
    assert_equal(stats.rejected, 606)
    print("Valid:", stats.cases, "; inputs:", stats.inputs, "; empty:", stats.empty, "; no moves:", stats.no_moves)
    print("Simultaneous:", stats.simultaneous, "; with >=2 unmoved:", stats.several_unmoved, "; negative controls:", stats.signed)
    print("Coordinate atoms:", stats.atoms, "; inverse cases:", stats.cases, "; paired invalid rejections:", stats.rejected)
    print("Exact dtype/shape/storage and Float64 bits; source/control inputs unchanged")
