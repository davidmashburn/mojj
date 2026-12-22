"""Count allocations with the same Darwin interposer as the window trial."""

from std.benchmark import keep
from std.ffi import external_call
from std.testing import assert_equal
from mojj import Noun
from mojj._syntax import parse
from trial import convert
from bench import prepare
from evaluate import evaluate


def begin():
    external_call["allocation_scope_begin", NoneType](Int32(1))


def end[label: StringLiteral]() raises -> UInt64:
    var calls: UInt64 = 0
    var size: UInt64 = 0
    var failures: UInt64 = 0
    external_call["allocation_scope_end", NoneType](
        Pointer(to=calls), Pointer(to=size), Pointer(to=failures)
    )
    assert_equal(failures, UInt64(0))
    print(label, calls, size)
    return calls


def main() raises:
    begin()
    assert_equal(end["empty"](), UInt64(0))
    begin()
    var control = List[Float64](length=64, fill=1.)
    keep(control.unsafe_ptr())
    assert_equal(end["control"](), UInt64(1))
    var phrase = String("mean of square")
    var ast = parse(phrase)
    var nodes = convert(ast)
    for _ in range(3):
        begin()
        var base = prepare[False](phrase)
        var compact = end["parse"]()
        begin()
        var extra = prepare[True](phrase)
        var typed = end["parse+convert"]()
        assert_equal(base, extra)
        assert_equal(typed, compact + 1)
        for n in [5, 4096]:
            var data = Noun(List[Float64](length=n, fill=2.))
            print("length", n)
            begin()
            var actual = evaluate[True](ast, nodes, data)
            var calls = end["typed"]()
            begin()
            var expected = evaluate[False](ast, nodes, data)
            var direct = end["compact"]()
            assert_equal(actual, expected)
            assert_equal(actual, 4.)
            assert_equal(calls, UInt64(0))
            assert_equal(direct, UInt64(0))
