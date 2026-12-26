"""Compare an embedded square fold with its materialized definition."""

from std.benchmark import keep
from std.memory import bitcast
from std.testing import assert_equal
from std.time import perf_counter_ns

from mojj import Expr, Noun
from mojj.verbs import Doubled, Insert, Plus, Times


@no_inline
def energy[compiled: Bool](x: Noun) raises -> Float64:
    comptime if compiled:
        return Expr["double of (sum of (times reflex))"].monad(x).as_float()
    var products = Times.dyad(x, x)
    return Doubled.monad(Insert[Plus].monad(products)).as_float()


def sample[compiled: Bool](mut x: Noun, reps: Int) raises -> Float64:
    var start = perf_counter_ns()
    for i in range(reps):
        x.float_values[0] = Float64(i % 17)
        keep(x.float_values.unsafe_ptr())
        keep(energy[compiled](x))
    return Float64(perf_counter_ns() - start) / Float64(reps)


def main() raises:
    print("length,block,materialized_ns,compiled_ns")
    for n in [16, 1024, 65536]:
        var values = List[Float64]()
        for i in range(n):
            values.append(Float64(i % 13 - 6) / 11.0)
        var x = Noun.from_owned_float64(values^)
        for i in range(17):
            x.float_values[0] = Float64(i)
            assert_equal(
                bitcast[DType.uint64](energy[True](x)),
                bitcast[DType.uint64](energy[False](x)),
            )
        var reps = 131072 // n
        for block in range(9):
            var reference: Float64
            var compiled: Float64
            if block % 2 == 0:
                reference = sample[False](x, reps)
                compiled = sample[True](x, reps)
            else:
                compiled = sample[True](x, reps)
                reference = sample[False](x, reps)
            print(n, block, reference, compiled, sep=",")
