"""Separate the extra conversion cost from per-tree recognition."""

from std.benchmark import keep
from std.testing import assert_equal
from std.time import perf_counter_ns
from mojj._syntax import Syntax, parse
from mojj._optimizer import _mapped_reduction
from trial import convert, mapped, TypedNode


comptime REPEATS = 10000


@no_inline
def prepare[typed: Bool](phrase: String) raises -> Int:
    var ast = parse(phrase)
    comptime if typed:
        var nodes = convert(ast)
        keep(nodes.unsafe_ptr())
        return len(nodes)
    else:
        keep(ast.nodes.unsafe_ptr())
        return len(ast.nodes)


@no_inline
def scan[typed: Bool](ast: Syntax, nodes: List[TypedNode]) -> Int:
    var count = 0
    for i in range(len(nodes)):
        comptime if typed:
            count += Int(mapped(nodes, i))
        else:
            count += Int(_mapped_reduction(ast, i))
    return count


def measure[typed: Bool](phrase: String, ast: Syntax, nodes: List[TypedNode]) raises:
    var size = 0
    var matches = 0
    var start = perf_counter_ns()
    for _ in range(REPEATS):
        size += prepare[typed](phrase)
    var elapsed = perf_counter_ns() - start
    start = perf_counter_ns()
    for _ in range(REPEATS):
        keep(nodes.unsafe_ptr())
        keep(ast.nodes.unsafe_ptr())
        matches += scan[typed](ast, nodes)
    var scanned = perf_counter_ns() - start
    assert_equal(size, REPEATS * len(nodes))
    assert_equal(matches, REPEATS)
    print(typed, Float64(elapsed) / REPEATS, Float64(scanned) / REPEATS)


def main() raises:
    var phrase = String("mean of square")
    var ast = parse(phrase)
    var nodes = convert(ast)
    print("typed prepare_ns scan_ns")
    for pair in range(14):
        if pair % 2 == 0:
            measure[False](phrase, ast, nodes)
            measure[True](phrase, ast, nodes)
        else:
            measure[True](phrase, ast, nodes)
            measure[False](phrase, ast, nodes)
