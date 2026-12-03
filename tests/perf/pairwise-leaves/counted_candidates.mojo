"""Scratch candidates. No production code; no timing or semantic relaxation."""
from std.collections import List
from std.ffi import external_call
from std.memory import bitcast
from std.math import nan
from mojj import Noun
from mojj.core import ScalarOp
from mojj._float64 import _rounded_intermediate
from mojj._pairwise_sum import _Float64Source, _ListSource, _pairwise_sum

struct Policy:
    comptime BLOCK = 0
    comptime AMBIGUOUS_LEAF = 1
    comptime REPLAY_JOIN = 2
    comptime AMBIGUOUS_NODE = 3
    comptime LEAF_LIMIT = 128
    comptime FLAG_INDEX = 128
    comptime SCRATCH_COUNT = 129
    comptime JOIN_COUNT = 129
    comptime JOIN_RIGHT = 64
    # All leaves have <=128 values. Below 2**1000, no leaf partial sum
    # can approach overflow. This is deliberately conservative.
    comptime SAFE_MAGNITUDE: UInt64 = 0x7e70000000000000
    comptime MAGNITUDE_MASK: UInt64 = 0x7fffffffffffffff
    comptime INFINITY: UInt64 = 0x7ff0000000000000
    comptime QUIET_BIT: UInt64 = 0x0008000000000000


@fieldwise_init
struct CachedMapped[
    Op: ScalarOp, o: Origin[mut=False], c: Origin[mut=True]
](_Float64Source):
    var values: Pointer[Float64, Self.o]
    var cache: Pointer[Float64, Self.c]
    var base: Int

    def at(self, index: Int) -> Float64:
        var value = _rounded_intermediate(Self.Op.apply(counted_read(self.values,index)))
        self.cache[unsafe_offset=index-self.base] = value
        var magnitude = bitcast[DType.uint64](value) & 0x7fffffffffffffff
        # Metadata is gathered during the only map traversal, not by a scan.
        if magnitude >= Policy.SAFE_MAGNITUDE:
            self.cache[unsafe_offset=Policy.FLAG_INDEX] = 1.0
        return value


@no_inline
def leaf[Op: ScalarOp, policy: Int, o: Origin[mut=False]](
    values: Pointer[Float64, o], start: Int, count: Int,
    mut scratch: List[Float64],
) -> Float64:
    _=external_call["count_leaf",Int](count)
    comptime if policy == Policy.AMBIGUOUS_LEAF or policy == Policy.AMBIGUOUS_NODE:
        scratch[Policy.FLAG_INDEX] = 0.0
        var source = CachedMapped[Op, o, origin_of(scratch)](
            values, scratch.unsafe_ptr(), start
        )
        var provisional = _pairwise_sum(source, start, count)
        if scratch[Policy.FLAG_INDEX] == 0.0:
            return provisional
        # Reuse mapped values, including sNaNs; never run Op.apply again.
        _=external_call["count_fallback",Int]()
        return _pairwise_sum(_ListSource(scratch), 0, count)
    else:
        for i in range(count):
            scratch[i] = _rounded_intermediate(Op.apply(counted_read(values,start+i)))
        return _pairwise_sum(_ListSource(scratch), 0, count)


@no_inline
def replay_join(left: Float64, right: Float64, mut join: List[Float64]) -> Float64:
    # Every other slot is -0.0. The 64/65 subtrees reproduce each already
    # reduced (therefore non-signaling) value exactly, including signed zero.
    # This asks the actual List reducer to execute its recursive combine.
    # Whether compilation really reuses the oracle's machine-code path is
    # still a target/build gate, not a claim of portable NaN semantics.
    _=external_call["count_join",Int]()
    join[0] = left
    join[Policy.JOIN_RIGHT] = right
    return _pairwise_sum(_ListSource(join), 0, Policy.JOIN_COUNT)


def node_requires_replay(left: Float64, right: Float64) -> Bool:
    var a = bitcast[DType.uint64](left)
    var b = bitcast[DType.uint64](right)
    var am = a & Policy.MAGNITUDE_MASK
    var bm = b & Policy.MAGNITUDE_MASK
    var an = am > Policy.INFINITY
    var bn = bm > Policy.INFINITY
    var conflict = an and bn and ((a | Policy.QUIET_BIT) != (b | Policy.QUIET_BIT))
    var signaling = (an and not Bool(a & Policy.QUIET_BIT)) or (bn and not Bool(b & Policy.QUIET_BIT))
    var invalid = (am == Policy.INFINITY) and (bm == Policy.INFINITY) and a != b
    return conflict or signaling or invalid


def tree_impl[Op: ScalarOp, policy: Int, o: Origin[mut=False]](
    values: Pointer[Float64, o], start: Int, count: Int,
    mut scratch: List[Float64], mut join: List[Float64],
) -> Float64:
    if count <= Policy.LEAF_LIMIT:
        return leaf[Op, policy](values, start, count, scratch)
    var split = count // 2
    split -= split % 8
    var left = tree[Op, policy](values, start, split, scratch, join)
    var right = tree[Op, policy](values, start+split, count-split, scratch, join)
    comptime if policy == Policy.REPLAY_JOIN:
        return replay_join(left, right, join)
    elif policy == Policy.AMBIGUOUS_NODE:
        if node_requires_replay(left, right):
            return replay_join(left, right, join)
        return left + right
    else:
        return left + right


@no_inline
def blocked[Op: ScalarOp, mean: Bool, policy: Int](y: Noun) -> Float64:
    var scratch = List[Float64](length=Policy.SCRATCH_COUNT, fill=-0.0)
    var join = List[Float64](length=Policy.JOIN_COUNT, fill=-0.0)
    var value = tree[Op, policy](y.float_values.unsafe_ptr(), 0, y.length(), scratch, join)
    # These operations are deliberately outside each block: no per-block
    # root +0, mean division, or otherwise changed rounding/grouping.
    var total = Float64(0.0) + value
    comptime if mean:
        return total / Float64(y.length()) if y.length() else nan[DType.float64]()
    else:
        return total

@no_inline
def counted_read[o:Origin[mut=False]](values:Pointer[Float64,o],index:Int) -> Float64:
    _=external_call["count_read",Int](index)
    return values[unsafe_offset=index]

def tree[Op:ScalarOp,policy:Int,o:Origin[mut=False]](values:Pointer[Float64,o],start:Int,count:Int,mut scratch:List[Float64],mut join:List[Float64]) -> Float64:
    _=external_call["count_enter",Int]()
    var value=tree_impl[Op,policy](values,start,count,scratch,join)
    _=external_call["count_exit",Int]()
    return value
