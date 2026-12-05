"""Bounded public-Expr check and native timing for a discovered reverse identity."""
from std.benchmark import keep
from std.sys import argv
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

from mojj import Expr, Noun
from mojj.nouns import NounDType
from mojj.strings import _Verb
from mojj._syntax import Kind

comptime REVERSE_TWICE = "modifier twice f is f of f\nreverse twice"
comptime IDENTITY = "identity"
comptime SQUARE_TWICE = "modifier twice f is f of f\nsquare twice"
comptime SQUARE_EXPLICIT = "square of square"


@no_inline
def evaluate[source: StringLiteral](x: Noun) raises -> Noun:
    return Expr[source].monad(x)


def input_value(i: Int, seed: Int) -> Int:
    # Bounded so even the fourth power is well inside signed Int64.
    return (i * 17 + seed * 7) % 31 - 15


def make_input(n: Int, seed: Int) -> Noun:
    var values = List[Int](length=n, fill=0)
    for i in range(n):
        values[i] = input_value(i, seed)
    return Noun(values)


def same(actual: Noun, expected: Noun) raises:
    assert_true(actual.dtype == NounDType.INT)
    assert_true(actual.dtype == expected.dtype)
    assert_equal(actual.rank, 1)
    assert_true(actual.same_shape(expected))
    assert_equal(actual.length(), expected.length())
    for i in range(actual.length()):
        assert_equal(actual.int_values[i], expected.int_values[i])


def check_input(x: Noun) raises:
    var reverse = evaluate[REVERSE_TWICE](x)
    var identity = evaluate[IDENTITY](x)
    same(reverse, x)
    same(identity, x)
    var square_twice = evaluate[SQUARE_TWICE](x)
    var square_explicit = evaluate[SQUARE_EXPLICIT](x)
    same(square_twice, square_explicit)
    for i in range(x.length()):
        var squared = x.int_values[i] * x.int_values[i]
        assert_equal(square_twice.int_values[i], squared * squared)


def check_lowered_control() raises:
    comptime T = _Verb[SQUARE_TWICE, Expr[SQUARE_TWICE].ast.root]
    comptime E = _Verb[SQUARE_EXPLICIT, Expr[SQUARE_EXPLICIT].ast.root]
    comptime assert T.current.kind == Kind.COMPOSE
    comptime assert E.current.kind == Kind.COMPOSE
    comptime assert T.ast.nodes[T.current.a].kind == Kind.SQUARE
    comptime assert T.ast.nodes[T.current.b].kind == Kind.SQUARE
    comptime assert E.ast.nodes[E.current.a].kind == Kind.SQUARE
    comptime assert E.ast.nodes[E.current.b].kind == Kind.SQUARE
    assert_equal(Expr[SQUARE_TWICE].describe(), Expr[SQUARE_EXPLICIT].describe())
    print("square_lowered_tree,COMPOSE(SQUARE SQUARE)")
    print("square_description," + Expr[SQUARE_TWICE].describe())
    print("reverse_description," + Expr[REVERSE_TWICE].describe())
    print("identity_description," + Expr[IDENTITY].describe())


def check_all() raises:
    check_lowered_control()
    for n in [0, 1, 16, 8192]:
        for seed in range(17):
            var x = make_input(n, seed)
            check_input(x)
        print("correctness", n, 17, "PASS", sep=",")


def run_batch[source: StringLiteral](mut x: Noun, reps: Int, seed: Int) raises -> Tuple[Int, Int]:
    var sink = 0
    var n = x.length()
    var start = perf_counter_ns()
    for i in range(reps):
        var lane = 0
        if n:
            lane = i % n
            x.int_values[lane] = input_value(i, seed)
        var result = evaluate[source](x)
        var value = result.int_values[lane] if n else result.length()
        keep(value)
        sink += value
    return (Int(perf_counter_ns() - start), sink)


def expected_sink[fourth_power: Bool](reps: Int, seed: Int, n: Int) -> Int:
    var sink = 0
    if n:
        for i in range(reps):
            var value = input_value(i, seed)
            comptime if fourth_power:
                value *= value
                value *= value
            sink += value
    return sink


def calibrate[source: StringLiteral](mut x: Noun) raises -> Int:
    var reps = 32
    var elapsed = run_batch[source](x, reps, 0)[0]
    while elapsed < 1_000_000:
        reps *= 2
        elapsed = run_batch[source](x, reps, 0)[0]
    # Roughly 8 ms per arm; correctness and calibration are outside samples.
    return max(32, (8_000_000 * reps) // max(1, elapsed))


def measure[source: StringLiteral, fourth_power: Bool](mut x: Noun, reps: Int, block: Int, pair: String, arm: String, position: Int) raises:
    var sample = run_batch[source](x, reps, block)
    assert_equal(sample[1], expected_sink[fourth_power](reps, block, x.length()))
    print(pair, x.length(), block, position, arm, reps, sample[0], sample[1], sep=",")


def timing(n: Int, blocks: Int) raises:
    var x = make_input(n, 0)
    var reverse_reps = calibrate[REVERSE_TWICE](x)
    var identity_reps = calibrate[IDENTITY](x)
    var square_twice_reps = calibrate[SQUARE_TWICE](x)
    var square_explicit_reps = calibrate[SQUARE_EXPLICIT](x)
    for block in range(blocks):
        if block % 2 == 0:
            measure[REVERSE_TWICE, False](x, reverse_reps, block, "reverse", "twice", 0)
            measure[IDENTITY, False](x, identity_reps, block, "reverse", "identity", 1)
            measure[SQUARE_TWICE, True](x, square_twice_reps, block, "square", "twice", 0)
            measure[SQUARE_EXPLICIT, True](x, square_explicit_reps, block, "square", "explicit", 1)
        else:
            measure[IDENTITY, False](x, identity_reps, block, "reverse", "identity", 0)
            measure[REVERSE_TWICE, False](x, reverse_reps, block, "reverse", "twice", 1)
            measure[SQUARE_EXPLICIT, True](x, square_explicit_reps, block, "square", "explicit", 0)
            measure[SQUARE_TWICE, True](x, square_twice_reps, block, "square", "twice", 1)


def main() raises:
    var args = argv()
    if len(args) == 1:
        check_all()
        return
    print("pair,n,block,position,arm,reps,elapsed_ns,sink")
    timing(Int(args[1]), Int(args[2]))
