"""Scratch throughput binary. --check has no clock reads. Timing refuses macOS."""
from std.collections import List
from std.ffi import external_call
from std.memory import bitcast
from std.sys import argv
from std.testing import assert_equal
from std.time import perf_counter_ns
from mojj import Noun
from mojj.core import ScalarOp
from mojj.scipy_special import LogExpit
from mojj.numpy_unary import _Absolute
from mojj._float64 import _rounded_intermediate
from candidates import Policy, blocked
from matrix import eager_map, eager_reduce, direct, OpId

struct Arm:
    comptime EAGER = 0
    comptime BLOCK = 1
    comptime NODE = 2

struct Scenario:
    comptime FINITE = 0
    comptime SINGLE = 1
    comptime CONFLICT = 2

@no_inline
def evaluate[op:Int, Op:ScalarOp, mean:Bool, arm:Int](y:Noun) raises -> Float64:
    comptime if arm==Arm.EAGER:
        var mapped=eager_map[op](y)
        return eager_reduce[mean](mapped)
    elif arm==Arm.BLOCK:
        return blocked[Op,mean,Policy.BLOCK](y)
    else:
        return blocked[Op,mean,Policy.AMBIGUOUS_NODE](y)

def fixture(n:Int,scenario:Int) -> Noun:
    var data=List[Float64](length=n,fill=0.0)
    for i in range(n):data[i]=Float64((13*i+17)%509-217)/11.0
    if scenario==Scenario.SINGLE:
        data[n-1]=bitcast[DType.float64](UInt64(0x7ff0000000000001))
    elif scenario==Scenario.CONFLICT:
        data[0]=bitcast[DType.float64](UInt64(0x7ff8000000000001))
        var right=64 if n==129 else n-1
        data[right]=bitcast[DType.float64](UInt64(0xfff0000007654321))
    return Noun(data^)

@no_inline
def measure[op:Int,Op:ScalarOp,mean:Bool,arm:Int](y:Noun,cell:Int,scenario:Int,block:Int,position:Int,oracle:UInt64) raises:
    var warm=bitcast[DType.uint64](evaluate[op,Op,mean,arm](y))
    assert_equal(warm,oracle,"warmup bits")
    var reps=max(1,524288//y.length())
    _=external_call["bench_reset",UInt64]()
    var start=perf_counter_ns()
    for rep in range(reps):
        _=external_call["bench_barrier",Int](y.float_values.unsafe_ptr())
        var bits=bitcast[DType.uint64](evaluate[op,Op,mean,arm](y))
        _=external_call["bench_sink",UInt64](bits,oracle)
    var elapsed=perf_counter_ns()-start
    var sink=external_call["bench_get",UInt64](0)
    var count=external_call["bench_get",UInt64](1)
    var errors=external_call["bench_get",UInt64](2)
    var last=external_call["bench_get",UInt64](3)
    print("sample",cell,block,position,arm,y.length(),scenario,Int(mean),reps,elapsed,oracle,last,count,errors,sink,sep=",")
    assert_equal(count,UInt64(reps),"sink count")
    assert_equal(errors,UInt64(0),"timed oracle bits")
    assert_equal(last,oracle,"last bits")

def exercise[op:Int,Op:ScalarOp,mean:Bool](cell:Int,n:Int,scenario:Int,block:Int,order:List[Int],checking:Bool) raises:
    var y=fixture(n,scenario)
    var mapped=eager_map[op](y)
    var oracle=bitcast[DType.uint64](eager_reduce[mean](mapped))
    comptime for arm in range(3):
        var bits=bitcast[DType.uint64](evaluate[op,Op,mean,arm](y))
        assert_equal(bits,oracle,"preflight UInt64 oracle")
    if checking:
        for i in range(n):
            var scalar=_rounded_intermediate(Op.apply(y.float_values[i]))
            assert_equal(bitcast[DType.uint64](scalar),bitcast[DType.uint64](mapped.float_values[i]),"mapped bits")
        print("check",cell,oracle,sep=",")
        return
    for position in range(3):
        comptime for arm in range(3):
            if order[position]==arm:
                measure[op,Op,mean,arm](y,cell,scenario,block,position,oracle)

def dispatch(cell:Int,block:Int,order:List[Int],checking:Bool) raises:
    if cell==0:exercise[OpId.LOG_EXPIT,LogExpit,False](cell,128,Scenario.FINITE,block,order,checking)
    elif cell==1:exercise[OpId.LOG_EXPIT,LogExpit,False](cell,129,Scenario.CONFLICT,block,order,checking)
    elif cell==2:exercise[OpId.LOG_EXPIT,LogExpit,False](cell,65536,Scenario.FINITE,block,order,checking)
    elif cell==3:exercise[OpId.LOG_EXPIT,LogExpit,True](cell,65536,Scenario.FINITE,block,order,checking)
    elif cell==4:exercise[OpId.LOG_EXPIT,LogExpit,False](cell,65536,Scenario.SINGLE,block,order,checking)
    elif cell==5:exercise[OpId.LOG_EXPIT,LogExpit,True](cell,65536,Scenario.SINGLE,block,order,checking)
    elif cell==6:exercise[OpId.LOG_EXPIT,LogExpit,False](cell,65536,Scenario.CONFLICT,block,order,checking)
    elif cell==7:exercise[OpId.LOG_EXPIT,LogExpit,True](cell,65536,Scenario.CONFLICT,block,order,checking)
    else:exercise[OpId.ABSOLUTE,_Absolute,False](cell,65536,Scenario.FINITE,block,order,checking)

# A context-specific diagnostic is reported, never required to fail standalone.
def diagnostic[op:Int,Op:ScalarOp](kind:Int) raises:
    var data=List[Float64](length=8,fill=0.375)
    var p=0 if kind==0 else 7
    var q=1 if kind==0 else 6
    data[p]=bitcast[DType.float64](UInt64(0x7ff0000000000001))
    data[q]=bitcast[DType.float64](UInt64(0x7ff0000007654321))
    var y=Noun(data^)
    var oracle=bitcast[DType.uint64](evaluate[op,Op,False,Arm.EAGER](y))
    var d=bitcast[DType.uint64](direct[Op,False](y))
    assert_equal(bitcast[DType.uint64](evaluate[op,Op,False,Arm.BLOCK](y)),oracle)
    assert_equal(bitcast[DType.uint64](evaluate[op,Op,False,Arm.NODE](y)),oracle)
    print("diagnostic",kind,oracle,d,sep=",")

def main() raises:
    var args=argv()
    if len(args)==2 and args[1]=="--check":
        var check_order:List[Int]=[0,1,2]
        for cell in range(9):dispatch(cell,0,check_order,True)
        diagnostic[OpId.LOG_EXPIT,LogExpit](0)
        diagnostic[OpId.ABSOLUTE,_Absolute](1)
        # Verify the *same* timed sink's rejection behavior with injected bad bits.
        _=external_call["bench_reset",UInt64]()
        _=external_call["bench_sink",UInt64](UInt64(0x7ff8000000000000),UInt64(0x7ff8000000000001))
        assert_equal(external_call["bench_get",UInt64](2),UInt64(1))
        print("negative_sink,PASS")
        return
    assert_equal(external_call["bench_native",Int](),1,"no timing on non-native-Linux x86")
    assert_equal(len(args),7,"--measure cell block arm0 arm1 arm2")
    assert_equal(args[1],"--measure")
    var cell=Int(args[2]);var block=Int(args[3])
    assert_equal(Int(cell>=0 and cell<9),1)
    var order:List[Int]=[Int(args[4]),Int(args[5]),Int(args[6])]
    assert_equal(Int(order[0]>=0 and order[0]<3 and order[1]>=0 and order[1]<3 and order[2]>=0 and order[2]<3),1)
    assert_equal(Int(order[0]!=order[1] and order[0]!=order[2] and order[1]!=order[2]),1)
    dispatch(cell,block,order,False)
