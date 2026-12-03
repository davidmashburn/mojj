from std.collections import List
from std.memory import bitcast
from mojj import Noun, scipy_special_log_expit, numpy_sum
from mojj.scipy_special import LogExpit
from mojj._mapped_numpy_sum import _MappedValues
from mojj.numpy_reductions import _Sum
from candidates import blocked, Policy

def main() raises:
    var data=List[Float64](length=8,fill=0.375)
    data[0]=bitcast[DType.float64](UInt64(0x7ff0000000000001))
    data[1]=bitcast[DType.float64](UInt64(0x7ff0000007654321))
    var y=Noun(data^)
    var mapped=scipy_special_log_expit(y)
    var eager=numpy_sum(mapped).as_float()
    var source=_MappedValues[LogExpit,origin_of(y.float_values)](y.float_values.unsafe_ptr())
    var direct=_Sum[False].source_lane(source,0,8,1)
    var a=blocked[LogExpit,False,Policy.BLOCK](y)
    var b=blocked[LogExpit,False,Policy.AMBIGUOUS_LEAF](y)
    var c=blocked[LogExpit,False,Policy.REPLAY_JOIN](y)
    print("minimal",bitcast[DType.uint64](eager),bitcast[DType.uint64](direct),bitcast[DType.uint64](a),bitcast[DType.uint64](b),bitcast[DType.uint64](c),sep=",")
    for i in range(8):
        print("mapped",i,bitcast[DType.uint64](mapped.float_values[i]),bitcast[DType.uint64](LogExpit.apply(y.float_values[i])),sep=",")
