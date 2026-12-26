"""Select the existing reduction kernel using a parsed arena at runtime."""

from std.benchmark import keep
from std.math import inf, isnan
from std.memory import bitcast
from std.testing import assert_equal, assert_raises, assert_true
from std.time import perf_counter_ns

from mojj import Expr, Noun
from mojj._syntax import Kind, Syntax, parse
from mojj._optimizer import _is_mean, _mapped_reduction, _reduce_map
from trial import Composition, Train, TypedNode, convert, mapped, primitive


@no_inline
def evaluate[typed: Bool](ast: Syntax, nodes: List[TypedNode], data: Noun) raises -> Float64:
    # Only trusted Float64 vectors from this trial reach the kernel.
    if not data.is_vector() or not data.is_float64():
        raise Error("expected a Float64 vector")
    var i = ast.root
    comptime if typed:
        if mapped(nodes, i):
            ref op = nodes[i].payload[Composition]
            if nodes[op.outer].payload.isa[Train]() and primitive(nodes[op.inner], Kind.SQUARE):
                return _reduce_map[List[Kind]([Kind.SQUARE]), False, True](data, data).as_float()
    else:
        ref n = ast.nodes[i]
        if _mapped_reduction(ast, i) and _is_mean(ast, n.a) and ast.nodes[n.b].kind == Kind.SQUARE:
            return _reduce_map[List[Kind]([Kind.SQUARE]), False, True](data, data).as_float()
    raise Error("expected mean of square")


def check() raises:
    var ast = parse("mean of square")
    var nodes = convert(ast)
    assert_equal(Expr["plus insert"].reduce([1.e16, -1.e16, 1.]), 0.0)
    var infinity = inf[DType.float64]()
    var payload = bitcast[DType.float64](UInt64(0xfff8000000000042))
    for values in [List[Float64](), List[Float64]([-0.0]), List[Float64]([1., 2., 3., 4.]),
                   List[Float64]([4., 3., 2., 1.]), List[Float64]([134217728., 1., 1., 1.]),
                   List[Float64]([1., 1., 1., 134217728.]), List[Float64]([infinity, -infinity]),
                   List[Float64]([payload, 1.]), List[Float64]([134217729., 1.25])]:
        var data = Noun(values)
        var expected = Expr["mean of square"].reduce(values)
        for actual in [evaluate[False](ast, nodes, data), evaluate[True](ast, nodes, data)]:
            if not len(values):
                assert_true(isnan(expected) and isnan(actual))
            else:
                assert_equal(bitcast[DType.uint64](actual), bitcast[DType.uint64](expected))
    for phrase in ["square", "plus insert of square", "mean of double"]:
        var wrong = parse(phrase)
        var other = convert(wrong)
        comptime for typed in range(2):
            with assert_raises(contains="expected mean of square"):
                _ = evaluate[Bool(typed)](wrong, other, Noun(List[Float64]([1., 2.])))
    with assert_raises(contains="expected a Float64 vector"):
        _ = evaluate[True](ast, nodes, Noun(1.))


def sample[typed: Bool](ast: Syntax, nodes: List[TypedNode], data: Noun, count: Int) raises:
    var total = Float64(0)
    var start = perf_counter_ns()
    for _ in range(count):
        keep(data.float_values.unsafe_ptr())
        total += evaluate[typed](ast, nodes, data)
    var elapsed = perf_counter_ns() - start
    assert_equal(total, Float64(count) * 4.)
    print(data.length(), typed, Float64(elapsed) / Float64(count))


def main() raises:
    check()
    var ast = parse("mean of square")
    var nodes = convert(ast)
    print("length typed evaluation_ns")
    for n in [5, 4096]:
        var data = Noun(List[Float64](length=n, fill=2.0))
        var count = 20000 if n == 5 else 512
        for pair in range(14):
            if pair % 2:
                sample[True](ast, nodes, data, count)
                sample[False](ast, nodes, data, count)
            else:
                sample[False](ast, nodes, data, count)
                sample[True](ast, nodes, data, count)
