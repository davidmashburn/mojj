"""Measure the shared owned transpose kernel, including the returned buffer."""

from std.sys import argv
from std.time import perf_counter_ns
from mojj import Expr, Noun


def ints(field: String) raises -> List[Int]:
    var values = List[Int]()
    for word in field.split(","):
        values.append(Int(word))
    return values^


def main() raises:
    var args = argv()
    var dims = ints(args[1])
    var order = ints(args[2])
    var reps = Int(args[3])
    var seed = Int(args[4])
    var count = 1
    for d in dims:
        count *= d
    var data = List[Int](capacity=count)
    for i in range(count):
        data.append((i * 17 + seed) % 997)
    var y = Noun(data)
    y.set_shape(dims)
    var control = Noun(order)
    var warm = Expr["transpose"].dyad(control, y)
    var sink = warm.length()
    var start = perf_counter_ns()
    for r in range(reps):
        if count:
            y.int_values[(r + seed) % count] = (r + seed) % 997
        var out = Expr["transpose"].dyad(control, y)
        sink += out.int_values[(r * 13 + seed) % count] if count else out.rank
    var elapsed = perf_counter_ns() - start
    print(elapsed, sink)
