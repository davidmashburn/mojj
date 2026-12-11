"""Compare a compiled derivative with its directly authored Float64 formula."""

from mojj import Expr
from mojj._syntax import parse
from std.benchmark import keep
from std.math import sin, cos
from std.sys import argv
from std.testing import assert_true
from std.time import perf_counter_ns

comptime SLOPE = "(square of sin) derivative"
comptime AUTHORED = "((2&*) of sin) times cos"
comptime DIRECT = ""


@no_inline
def evaluate[source: StringLiteral](x: Float64) raises -> Float64:
    comptime if source == DIRECT:
        return (2.0 * sin(x)) * cos(x)
    else:
        return Expr[source].apply(x)


def sample_point(i: Int) -> Float64:
    return Float64(i % 257 - 96) / 64.0


def batch[source: StringLiteral](phase: StringLiteral, round_index: Int, calls: Int) raises:
    var checksum = 0.0
    var start = perf_counter_ns()
    for i in range(calls):
        var y = evaluate[source](sample_point(i))
        keep(y)
        checksum += y
    var elapsed = Int(perf_counter_ns() - start)
    print(phase, round_index, calls, elapsed, checksum, sep=",")


def main() raises:
    var args = argv()
    var calls = Int(args[1]) if len(args) > 1 else 16384
    var rounds = Int(args[2]) if len(args) > 2 else 7
    assert_true(calls > 0 and rounds > 0)
    # Report allocated syntax nodes, including parser bookkeeping.
    for phrase in ["square of sin", SLOPE, AUTHORED]:
        var tree = parse(phrase)
        assert_true(tree.error == "")
        print("nodes", phrase, len(tree.nodes), sep=",")
    # Double-angle identity supplies an independent value check before timing.
    for i in range(257):
        var x = sample_point(i)
        var expected = sin(2.0 * x)
        assert_true(abs(evaluate[SLOPE](x) - expected) <= 2e-15)
        assert_true(abs(evaluate[AUTHORED](x) - expected) <= 2e-15)
        assert_true(abs(evaluate[DIRECT](x) - expected) <= 2e-15)
    for r in range(rounds):
        if r % 3 == 0:
            batch[SLOPE]("derived", r, calls)
            batch[AUTHORED]("authored", r, calls)
            batch[DIRECT]("hand", r, calls)
        elif r % 3 == 1:
            batch[AUTHORED]("authored", r, calls)
            batch[DIRECT]("hand", r, calls)
            batch[SLOPE]("derived", r, calls)
        else:
            batch[DIRECT]("hand", r, calls)
            batch[SLOPE]("derived", r, calls)
            batch[AUTHORED]("authored", r, calls)
