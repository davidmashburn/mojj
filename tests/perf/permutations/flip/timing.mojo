from std.sys import argv
from std.time import perf_counter_ns
from mojj.nouns import Noun
from flip_candidate import numpy_flip
def numbers(s:StringSlice) raises->List[Int]:
    var z=List[Int]()
    for i in s.split(): z.append(Int(i))
    return z^
def main() raises:
    var a=argv();var dims=numbers(a[1]);var axes=numbers(a[2]);var mode=Int(a[3])
    var reps=Int(a[4]);var seed=Int(a[5]);var size=1
    for d in dims:size*=d
    var y:Noun
    if mode==2:
        var v=List[Bool]()
        for i in range(size): v.append(((i*529+seed)%941)>831)
        y=Noun(v)
    elif mode==1:
        var v=List[Int]()
        for i in range(size):v.append((i*529+seed)%941)
        y=Noun(v)
    else:
        var v=List[Float64]()
        for i in range(size):v.append(Float64((i*529+seed)%941))
        y=Noun.from_owned_float64(v^)
    y.set_shape(dims)
    var warm=numpy_flip(y,axes)
    var sink=Float64(warm.length());var start=perf_counter_ns()
    for r in range(reps):
        var result=numpy_flip(y,axes);var i=(r*13+seed)%size
        if mode==2:sink+=Float64(Int(result.bool_values[i]))
        elif mode==1:sink+=Float64(result.int_values[i])
        else:sink+=result.float_values[i]
    print(perf_counter_ns()-start,sink)
