from std.benchmark import keep
from std.memory import bitcast
from std.testing import assert_equal
from std.time import perf_counter_ns
from std.sys import argv
from mojj import Noun, Expr
from mojj.numpy_arrays import numpy_add, numpy_diff

trait Producer:
    @staticmethod
    def at(x: Noun, w: Noun, i: Int, j: Int) -> Float64:
        ...

struct Signal(Producer):
    @staticmethod
    def at(x: Noun, w: Noun, i: Int, j: Int) -> Float64:
        return x.float_values[i+j]

struct Weight(Producer):
    @staticmethod
    def at(x: Noun, w: Noun, i: Int, j: Int) -> Float64:
        return w.float_values[w.length()-1-j]

struct Offset[P: Producer](Producer):
    @staticmethod
    def at(x: Noun, w: Noun, i: Int, j: Int) -> Float64:
        return Self.P.at(x, w, i, j) + w.float_value

struct Delta[P: Producer](Producer):
    @staticmethod
    def at(x: Noun, w: Noun, i: Int, j: Int) -> Float64:
        return Self.P.at(x,w,i+1,j) - Self.P.at(x,w,i,j)

struct Multiply[A: Producer,B: Producer](Producer):
    @staticmethod
    def at(x: Noun, w: Noun, i: Int, j: Int) -> Float64:
        return Self.A.at(x,w,i,j) * Self.B.at(x,w,i,j)

struct FoldRight[P: Producer](Producer):
    @staticmethod
    def at(x: Noun, w: Noun, i: Int, j: Int) -> Float64:
        var last = w.length()-1
        var total = Self.P.at(x,w,i,last)
        for t in range(last-1,-1,-1):
            total = Self.P.at(x,w,i,t) + total
        return total

def collect[P: Producer](x: Noun,w: Noun,n: Int) -> Noun:
    var out = List[Float64](capacity=n)
    for i in range(n):
        out.append(P.at(x,w,i,0))
    return Noun.from_owned_float64(out^)

def evaluate[conv: Bool,fused: Bool](x: Noun,w: Noun) raises -> Noun:
    comptime if conv:
        comptime if fused:
            return collect[FoldRight[Multiply[Signal,Weight]]](x,w,max(0,x.length()-w.length()+1))
        else:
            return Expr["((# @ [) ]\\ ]) (+/ . *) (|. @ [)"].dyad(w,x)
    else:
        comptime if fused:
            return collect[Delta[Offset[Signal]]](x,w,max(0,x.length()-1))
        else:
            return numpy_diff(numpy_add(x,w))

def check[conv: Bool](x: Noun,w: Noun) raises:
    var a=evaluate[conv,False](x,w)
    var b=evaluate[conv,True](x,w)
    assert_equal(a.dims(),b.dims())
    assert_equal(a.dtype==b.dtype,True)
    for i in range(a.length()):
        assert_equal(bitcast[DType.uint64](a.float_values[i]),bitcast[DType.uint64](b.float_values[i]))

def bench[conv: Bool,fused: Bool](mut x: Noun,w: Noun,reps: Int) raises:
    var out=evaluate[conv,fused](x,w)
    var start=perf_counter_ns()
    var c: Float64=0
    for i in range(reps):
        x.float_values[0]=Float64(i%17)
        out=evaluate[conv,fused](x,w)
        c+=out.float_values[0]
        keep(out.float_values.unsafe_ptr())
    print(conv,fused,x.length(),reps,perf_counter_ns()-start,c,sep=",")

def check_reordered(x: Noun,b: Noun) raises:
    var a=numpy_add(numpy_diff(x),b)
    var y=collect[Offset[Delta[Signal]]](x,b,max(0,x.length()-1))
    assert_equal(a.dims(),y.dims())
    for i in range(y.length()):
        assert_equal(bitcast[DType.uint64](a.float_values[i]),bitcast[DType.uint64](y.float_values[i]))

def main() raises:
    var args=argv()
    var n=Int(args[1])
    var xs=List[Float64]()
    for i in range(n):
        xs.append(Float64((i*31+2)%43-21)/7)
    var x=Noun.from_owned_float64(xs^)
    var w=Noun(List[Float64]([2.,-3.,7.,-0.,0.125]))
    var b=Noun(2.5)
    var nan=bitcast[DType.float64](UInt64(0x7ff8000000000003))
    var inf=bitcast[DType.float64](UInt64(0x7ff0000000000000))
    for a in [x.copy(), Noun(List[Float64]([inf,-inf,nan,0.,-0.])), Noun(List[Float64]()),Noun(List[Float64]([-0.])),Noun(List[Float64]([1.e16,-1.e16,1.,-0.,0.,1.]))]:
        check[True](a,w)
        check[True](a,Noun(List[Float64]([1.])))
        check[True](a,Noun(List[Float64]([1.,1.,1.])))
        check[False](a,b)
        check_reordered(a,b)
    if args[2]=="reverse":
        bench[True,True](x,w,20)
        bench[True,False](x,w,20)
        bench[False,True](x,b,100)
        bench[False,False](x,b,100)
    else:
        bench[False,False](x,b,100)
        bench[False,True](x,b,100)
        bench[True,False](x,w,20)
        bench[True,True](x,w,20)
