from mojj import Expr, Noun
from std.benchmark import keep
from std.sys import argv
from std.testing import assert_equal
from std.time import perf_counter_ns

comptime EXPANDED = "((halve of halve) of (halve of halve)) of ((halve of halve) of (halve of halve))"
comptime COUNTED = "halve repeat 8"

def measure[phrase: StringLiteral](mut x: Noun, reps: Int) raises -> Tuple[Int, Float64]:
    var start = perf_counter_ns()
    var sink = Float64(0)
    for i in range(reps):
        var lane = i % x.length()
        x.float_values[lane] = Float64(i - 4)
        var result = Expr[phrase].monad(x)
        var value = result.float_values[lane]
        keep(value)
        sink += value
    return (Int(perf_counter_ns() - start), sink)

def main() raises:
    var args = argv()
    var n = Int(args[1])
    var reps = Int(args[2])
    var values = List[Float64](capacity=n)
    for i in range(n):
        values.append(Float64(i - 17))
    var x = Noun.from_owned_float64(values^)
    var expanded = Expr[EXPANDED].monad(x)
    var counted = Expr[COUNTED].monad(x)
    for i in range(n):
        assert_equal(expanded.float_values[i], Float64(i - 17) / 256)
        assert_equal(counted.float_values[i], expanded.float_values[i])
    for arm in args[3]:
        var sample: Tuple[Int, Float64]
        if arm == "e":
            sample = measure[EXPANDED](x, reps)
        else:
            sample = measure[COUNTED](x, reps)
        assert_equal(sample[1], Float64(reps * (reps - 1) // 2 - 4 * reps) / 256)
        print(arm, sample[0], sep=",")
