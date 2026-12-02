from std.sys import argv
from std.time import perf_counter_ns
from mojj import Noun, numpy_add, scipy_special_xlogy


def values(dims: List[Int], seed: Int) raises -> Noun:
    var count = 1
    for d in dims:
        count *= d
    var data = List[Float64](capacity=count)
    for i in range(count):
        data.append(1.0 + Float64(((i + seed) * 37) % 113) / 113.0)
    var array = Noun.from_owned_float64(data^)
    array.set_shape(dims)
    return array^


def dims(arg: String) raises -> List[Int]:
    var out = List[Int]()
    for item in arg.split(","):
        out.append(Int(item))
    return out^


def run[log: Bool](x: Noun, y: Noun, reps: Int) raises:
    var sink = Float64(0)
    var before = perf_counter_ns()
    for r in range(reps):
        var result: Noun
        comptime if log:
            result = scipy_special_xlogy(x, y)
        else:
            result = numpy_add(x, y)
        sink += result.float_values[(r * 1387) % len(result.float_values)]
    print(perf_counter_ns() - before, sink)


def main() raises:
    var args = argv()
    var x = values(dims(args[1]), Int(args[4]))
    var y = values(dims(args[2]), Int(args[4]) + 5)
    if args[5] == "log":
        run[True](x, y, 1)
        run[True](x, y, Int(args[3]))
    else:
        run[False](x, y, 1)
        run[False](x, y, Int(args[3]))
