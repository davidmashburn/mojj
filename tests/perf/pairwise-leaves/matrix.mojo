"""Uninstrumented direct-reader counterexample search; no timings."""
from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal
from std.math import inf, isnan
from mojj import Noun, numpy_sum, numpy_mean, scipy_special_log_expit, scipy_special_entr, numpy_absolute, numpy_log1p
from mojj.core import ScalarOp
from mojj.scipy_special import LogExpit
from mojj.scipy_entropy import Entr
from mojj.numpy_unary import _Absolute
from mojj.scientific import Log1p
from mojj._mapped_numpy_sum import _MappedValues
from mojj.numpy_reductions import _Sum
from mojj._float64 import _rounded_intermediate
from mojj._pairwise_sum import _Float64Source

struct OpId:
    comptime LOG_EXPIT = 0
    comptime ENTR = 1
    comptime ABSOLUTE = 2
    comptime LOG1P = 3
    comptime IDENTITY = 4

@fieldwise_init
struct OpaqueMapped[Op: ScalarOp, o: Origin[mut=False]](_Float64Source):
    var values: Pointer[Float64, Self.o]
    @no_inline
    def at(self, i: Int) -> Float64:
        return _rounded_intermediate(Self.Op.apply(self.values[unsafe_offset=i]))

@no_inline
def direct[Op: ScalarOp, mean: Bool](y: Noun) -> Float64:
    var source = _MappedValues[Op, origin_of(y.float_values)](y.float_values.unsafe_ptr())
    return _Sum[mean].source_lane(source, 0, y.length(), 1)

@no_inline
def opaque[Op: ScalarOp, mean: Bool](y: Noun) -> Float64:
    var source = OpaqueMapped[Op, origin_of(y.float_values)](y.float_values.unsafe_ptr())
    return _Sum[mean].source_lane(source, 0, y.length(), 1)

@no_inline
def eager_map[op: Int](y: Noun) raises -> Noun:
    comptime if op == OpId.LOG_EXPIT:
        return scipy_special_log_expit(y)
    elif op == OpId.ENTR:
        return scipy_special_entr(y)
    elif op == OpId.ABSOLUTE:
        return numpy_absolute(y)
    elif op == OpId.LOG1P:
        return numpy_log1p(y)
    else:
        return _UnaryWord["identity",Identity].monad(y)

@no_inline
def eager_reduce[mean: Bool](y: Noun) raises -> Float64:
    comptime if mean:
        return numpy_mean(y).as_float()
    else:
        return numpy_sum(y).as_float()

from mojj._unary_word import _UnaryWord
from candidates import Policy, blocked

struct Identity(ScalarOp):
    @staticmethod
    def apply(x:Float64) -> Float64:
        return x
    @staticmethod
    def describe() -> String:
        return "identity"

struct Stats:
    var cases:Int
    var direct_bad:Int
    var block_bad:Int
    var ambiguous_bad:Int
    var replay_bad:Int
    var node_bad:Int
    def __init__(out self):
        self.cases=0;self.direct_bad=0;self.block_bad=0
        self.ambiguous_bad=0;self.replay_bad=0;self.node_bad=0

@no_inline
def check[op:Int,Op:ScalarOp,mean:Bool](mut stats:Stats,y:Noun,p:Int,q:Int,a:UInt64,b:UInt64) raises:
    var mapped=eager_map[op](y)
    var e=bitcast[DType.uint64](eager_reduce[mean](mapped))
    var d=bitcast[DType.uint64](direct[Op,mean](y))
    var aa=bitcast[DType.uint64](blocked[Op,mean,Policy.BLOCK](y))
    var bb=bitcast[DType.uint64](blocked[Op,mean,Policy.AMBIGUOUS_LEAF](y))
    var cc=bitcast[DType.uint64](blocked[Op,mean,Policy.REPLAY_JOIN](y))
    var dd=bitcast[DType.uint64](blocked[Op,mean,Policy.AMBIGUOUS_NODE](y))
    stats.cases+=1
    stats.direct_bad+=Int(e!=d);stats.block_bad+=Int(e!=aa)
    stats.ambiguous_bad+=Int(e!=bb);stats.replay_bad+=Int(e!=cc);stats.node_bad+=Int(e!=dd)
    if (e!=aa and stats.block_bad<=2) or (e!=bb and stats.ambiguous_bad<=2) or (e!=cc and stats.replay_bad<=2) or (e!=dd and stats.node_bad<=2):
        print("candidate_mismatch",op,Int(mean),y.length(),p,q,a,b,e,d,aa,bb,cc,dd,sep=",")

def summary[op:Int,mean:Bool](stats:Stats,n:Int,suite:Int):
    print("summary",suite,op,Int(mean),n,stats.cases,stats.direct_bad,stats.block_bad,stats.ambiguous_bad,stats.replay_bad,stats.node_bad,sep=",")
def run[op: Int, Op: ScalarOp, mean: Bool](n: Int) raises:
    var stats=Stats()
    var payloads:List[UInt64]=[
        0x7ff0000000000001,0xfff0000000000001,
        0x7ff8000000000001,0xfff8000000000001,
        0x7ff0000007654321,0xfff8000007654321,
        0x7fffffffffffffff,0xffffffffffffffff,
    ]
    var positions=List[Int]()
    for p in [0,1,7,8,n//2,n-2,n-1]:
        if p>=0 and p<n:
            var present=False
            for existing in positions:
                present |= existing==p
            if not present:
                positions.append(p)
    var data=List[Float64](length=n,fill=0.375)
    check[op,Op,mean](stats,Noun(data),-1,-1,0,0)
    for p in positions:
        for a in payloads:
            data[p]=bitcast[DType.float64](a)
            check[op,Op,mean](stats,Noun(data),p,-1,a,0)
            data[p]=0.375
    for i in range(len(positions)):
        for j in range(i+1,len(positions)):
            var p=positions[i];var q=positions[j]
            for a in payloads:
                for b in payloads:
                    data[p]=bitcast[DType.float64](a);data[q]=bitcast[DType.float64](b)
                    check[op,Op,mean](stats,Noun(data),p,q,a,b)
                    data[p]=0.375;data[q]=0.375
    # Dense conflicting identities exercise all eight independent lanes and split joins.
    if n:
        for phase in range(8):
            for i in range(n):
                data[i]=bitcast[DType.float64](payloads[(i+phase)%8])
            check[op,Op,mean](stats,Noun(data),-2,phase,0,0)
    summary[op,mean](stats,n,0)

def extra[op:Int,Op:ScalarOp,mean:Bool](n:Int) raises:
    var stats=Stats()
    var atoms:List[UInt64]=[
        0x0000000000000000,0x8000000000000000,
        0x0000000000000001,0x8000000000000001,
        0x3ff0000000000000,0xbff0000000000000,
        0x4341c37937e08000,0xc341c37937e08000,
        0x7fefffffffffffff,0xffefffffffffffff,
        0x7ff0000000000000,0xfff0000000000000,
        0x7ff0000000000001,0x7ff8000000000001,
        0xfff0000000000001,0xfff8000000000001,
        0x7ff8000007654321,0xfff8000007654321,
        0xc000000000000000,0x3fe0000000000000,
    ]
    var data=List[Float64](length=n,fill=-0.0)
    for a in atoms:
        for i in range(n): data[i]=bitcast[DType.float64](a)
        check[op,Op,mean](stats,Noun(data),-3,-1,a,0)
    if n>1:
        for a in atoms:
            for b in atoms:
                for i in range(n):
                    data[i]=bitcast[DType.float64](a if i%2==0 else b)
                check[op,Op,mean](stats,Noun(data),-4,-1,a,b)
                # Put identities in different tree children, with a possible
                # infinity-generated NaN competing with a mapped payload.
                for i in range(n): data[i]=-0.0
                data[0]=bitcast[DType.float64](a)
                data[n//2]=bitcast[DType.float64](b)
                if n>8:
                    data[1]=bitcast[DType.float64](UInt64(0x7ff0000000000000))
                    data[2]=bitcast[DType.float64](UInt64(0xfff0000000000000))
                check[op,Op,mean](stats,Noun(data),-5,-1,a,b)
    summary[op,mean](stats,n,1)

def main() raises:
    print("summary columns:suite,op,mean,n,cases,direct_bad,block_bad,ambiguous_leaf_bad,replay_bad,ambiguous_node_bad")
    for n in [0,1,2,7,8,9,15,16,17,31,32,127,128,129,255,256,257,1024]:
        run[OpId.LOG_EXPIT,LogExpit,False](n)
        run[OpId.LOG_EXPIT,LogExpit,True](n)
        run[OpId.ENTR,Entr,False](n)
        run[OpId.ENTR,Entr,True](n)
        run[OpId.ABSOLUTE,_Absolute,False](n)
        run[OpId.ABSOLUTE,_Absolute,True](n)
    for n in [0,1,2,7,8,9,16,17,127,128,129,255,256,257,511,513,1024,2049]:
        extra[OpId.IDENTITY,Identity,False](n)
        extra[OpId.IDENTITY,Identity,True](n)
        extra[OpId.LOG1P,Log1p,False](n)
        extra[OpId.LOG1P,Log1p,True](n)
        extra[OpId.LOG_EXPIT,LogExpit,False](n)
        extra[OpId.LOG_EXPIT,LogExpit,True](n)
