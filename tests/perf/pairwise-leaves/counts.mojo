"""Opaque work/allocation probe, never timing or bit-correctness evidence."""
from std.collections import List
from std.ffi import external_call
from std.memory import bitcast
from std.testing import assert_equal
from mojj import Noun
from mojj.core import ScalarOp
from mojj.scipy_special import LogExpit
from mojj.scientific import Log1p
from counted_candidates import Policy, blocked

struct CountOp[Op:ScalarOp](ScalarOp):
    @staticmethod
    def apply(x:Float64) -> Float64:
        _=external_call["count_map",Int]()
        return Self.Op.apply(x)
    @staticmethod
    def describe() -> String:
        return "counted"

@no_inline
def check[Op:ScalarOp,policy:Int](n:Int,scenario:Int) raises:
    var data=List[Float64](length=n,fill=0.375)
    if n:
        if scenario==1:
            data[n-1]=bitcast[DType.float64](UInt64(0x7ff0000000000001))
        elif scenario==2:
            data[0]=bitcast[DType.float64](UInt64(0x7ff8000000000001))
            data[n-1]=bitcast[DType.float64](UInt64(0xfff0000007654321))
        elif scenario==3:
            for i in range(n):data[i]=bitcast[DType.float64](UInt64(0x7ff8000000000001) if i%2 else UInt64(0xfff8000007654321))
        elif scenario==4:
            for i in range(n):data[i]=bitcast[DType.float64](UInt64(0x7ff0000000000000) if i%2 else UInt64(0xfff0000000000000))
        elif scenario==5:
            for i in range(n):data[i]=-2.0
    var y=Noun(data^)
    _=external_call["count_reset",Int]()
    var result=blocked[CountOp[Op],False,policy](y)
    _=external_call["count_stop",Int]()
    var reads=external_call["count_get",Int](0)
    var maps=external_call["count_get",Int](1)
    var order=external_call["count_get",Int](2)
    assert_equal(reads,n);assert_equal(maps,n);assert_equal(order,0)
    print("counts",policy,n,scenario,reads,maps,order,external_call["count_get",Int](3),external_call["count_get",Int](4),external_call["count_get",Int](5),external_call["count_get",Int](6),external_call["count_get",Int](7),external_call["count_get",Int](8),external_call["count_get",Int](9),external_call["count_get",Int](10),external_call["count_get",Int](11),bitcast[DType.uint64](result),sep=",")

def main() raises:
    print("columns:policy,n,scenario,raw_reads,map_entries,order_failures,peak_tree_depth,leaves,leaf_fallbacks,join_replays,aligned_allocations,aligned_frees,total_requested_bytes,peak_requested_live_bytes,end_requested_live_bytes,result_bits")
    for n in [0,1,7,8,9,127,128,129,257,1024,65536]:
        for scenario in range(6):
            check[LogExpit,Policy.BLOCK](n,scenario)
            check[LogExpit,Policy.AMBIGUOUS_LEAF](n,scenario)
            check[LogExpit,Policy.REPLAY_JOIN](n,scenario)
            check[LogExpit,Policy.AMBIGUOUS_NODE](n,scenario)
    for n in [8,129,257,65536]:
        check[Log1p,Policy.AMBIGUOUS_NODE](n,5)
