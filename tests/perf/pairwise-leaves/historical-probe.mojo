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
    else:
        return numpy_log1p(y)

@no_inline
def eager_reduce[mean: Bool](y: Noun) raises -> Float64:
    comptime if mean:
        return numpy_mean(y).as_float()
    else:
        return numpy_sum(y).as_float()

struct Stats:
    var cases: Int
    var finite: Int
    var homogeneous: Int
    var conflicting: Int
    var direct_bad: Int
    var opaque_bad: Int
    var direct_homogeneous_bad: Int
    var opaque_homogeneous_bad: Int
    var first_bad: Int
    var last_bad: Int
    def __init__(out self):
        self.cases=0;self.finite=0;self.homogeneous=0;self.conflicting=0
        self.direct_bad=0;self.opaque_bad=0
        self.direct_homogeneous_bad=0;self.opaque_homogeneous_bad=0
        self.first_bad=0;self.last_bad=0

@no_inline
def check[op: Int, Op: ScalarOp, mean: Bool](mut stats: Stats, y: Noun, p: Int, q: Int, a: UInt64, b: UInt64) raises:
    var mapped=eager_map[op](y)
    var e=bitcast[DType.uint64](eager_reduce[mean](mapped))
    var d=bitcast[DType.uint64](direct[Op,mean](y))
    var z=bitcast[DType.uint64](opaque[Op,mean](y))
    var first=UInt64(0);var last=UInt64(0);var seen=False;var conflict=False
    for x in mapped.float_values:
        var bits=bitcast[DType.uint64](x)
        if (bits & 0x7fffffffffffffff)>0x7ff0000000000000:
            var quiet=bits | 0x0008000000000000
            if seen:
                conflict |= quiet != first
            else:
                first=quiet
                seen=True
            last=quiet
    stats.cases+=1
    stats.direct_bad+=Int(e!=d);stats.opaque_bad+=Int(e!=z)
    if seen:
        stats.first_bad+=Int(e!=first);stats.last_bad+=Int(e!=last)
        if conflict:
            stats.conflicting+=1
        else:
            stats.homogeneous+=1
            stats.direct_homogeneous_bad+=Int(e!=d)
            stats.opaque_homogeneous_bad+=Int(e!=z)
    else:
        stats.finite+=1
    if e!=d and stats.direct_bad<=4:
        print("mismatch",op,Int(mean),y.length(),p,q,a,b,e,d,z,Int(conflict),sep=",")
    if e!=z and stats.opaque_bad<=2:
        print("opaque_mismatch",op,Int(mean),y.length(),p,q,a,b,e,d,z,Int(conflict),sep=",")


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
    print("summary",op,Int(mean),n,stats.cases,stats.finite,stats.homogeneous,stats.conflicting,stats.direct_bad,stats.opaque_bad,stats.direct_homogeneous_bad,stats.opaque_homogeneous_bad,stats.first_bad,stats.last_bad,sep=",")


def main() raises:
    print("summary columns:op,mean,n,cases,no_mapped_nan,homogeneous,conflicting,direct_mismatch,opaque_mismatch,direct_homogeneous_mismatch,opaque_homogeneous_mismatch,first_mismatch,last_mismatch")
    for n in [0,1,2,7,8,9,15,16,17,31,32,127,128,129,255,256,257,1024]:
        run[OpId.LOG_EXPIT,LogExpit,False](n)
        run[OpId.LOG_EXPIT,LogExpit,True](n)
        run[OpId.ENTR,Entr,False](n)
        run[OpId.ENTR,Entr,True](n)
        run[OpId.ABSOLUTE,_Absolute,False](n)
        run[OpId.ABSOLUTE,_Absolute,True](n)
    var domain=Log1p.apply(-2.)
    assert_equal(Int(isnan(domain)),1,"finite input creates mapped NaN")
    print("domain",bitcast[DType.uint64](Float64(-2.)),bitcast[DType.uint64](domain),sep=",")
