from std.sys import argv
from std.time import perf_counter_ns
from std.testing import assert_equal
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


def check[log_op: Bool](x: Noun, y: Noun) raises:
    var result: Noun
    comptime if log_op:
        result = scipy_special_xlogy(x, y)
    else:
        result = numpy_add(x, y)
    var a = x.dims()
    var b = y.dims()
    var rank = max(len(a), len(b))
    var shape = List[Int]()
    for k in range(rank):
        shape.append(max(a[k - rank + len(a)] if k >= rank - len(a) else 1,
                         b[k - rank + len(b)] if k >= rank - len(b) else 1))
    assert_equal(result.dims(), shape)
    for flat in range(result.length()):
        var rem = flat
        var left = 0
        var right = 0
        var ls = 1
        var rs = 1
        for k in range(rank - 1, -1, -1):
            var coord = rem % shape[k]
            rem //= shape[k]
            if k >= rank - len(a):
                var extent = a[k - rank + len(a)]
                left += (coord if extent > 1 else 0) * ls
                ls *= extent
            if k >= rank - len(b):
                var extent = b[k - rank + len(b)]
                right += (coord if extent > 1 else 0) * rs
                rs *= extent
        var expected: Float64
        comptime if log_op:
            # Same scalar oracle as tests/scipy/entropy/replay.mojo. This
            # isolates broadcasting from differing math-library intrinsics.
            expected = scipy_special_xlogy(Noun(x.float_values[left]), Noun(y.float_values[right])).float_value
        else:
            expected = x.float_values[left] + y.float_values[right]
        assert_equal(result.float_values[flat], expected)


def main() raises:
    var args = argv()
    var x = values(dims(args[1]), Int(args[4]))
    var y = values(dims(args[2]), Int(args[4]) + 5)
    if args[5] == "log":
        check[True](x, y)
    else:
        check[False](x, y)
    if len(args) > 6 and args[6] == "check":
        print("correct")
        return
    if args[5] == "log":
        run[True](x, y, 1)
        run[True](x, y, Int(args[3]))
    else:
        run[False](x, y, 1)
        run[False](x, y, Int(args[3]))
