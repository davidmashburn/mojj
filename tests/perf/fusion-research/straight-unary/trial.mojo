"""Counterbalanced public words, public Expr and two in-place split schedules."""
from std.benchmark import keep
from std.ffi import external_call
from std.math import inf
from std.memory import bitcast
from std.sys import argv
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns
from mojj import Expr, Noun
from mojj.numpy_unary import UnaryRegistry
from mojj.strings import _Verb


struct Schedule:
    comptime eager = 0
    comptime public_expr = 1
    comptime pull = 2
    comptime split = 3
    comptime tiled = 4
    comptime unchecked = 5


def evaluate[source: StringLiteral, schedule: Int](x: Noun) raises -> Noun:
    comptime R = _Verb[source, Expr[source].ast.root].Region
    comptime assert len(R.stages) == 3 and R.differences == 0
    comptime if schedule == Schedule.public_expr:
        return Expr[source].monad(x)
    elif schedule == Schedule.pull:
        # Freeze the checked schedule so a later lowering still has a control.
        var length = max(0, len(x.float_values) - R.differences)
        var result = List[Float64](length=length, fill=0.)
        for i in range(length):
            result[i] = R.element[len(R.stages)](x.float_values, i)
        return Noun.from_owned_float64(result^)
    elif schedule == Schedule.eager:
        comptime First = UnaryRegistry.words[UnaryRegistry.index(R.ast.name_at(R.ast.nodes[R.stages[0]].position))]
        comptime Middle = UnaryRegistry.words[UnaryRegistry.index(R.ast.name_at(R.ast.nodes[R.stages[1]].position))]
        comptime Last = UnaryRegistry.words[UnaryRegistry.index(R.ast.name_at(R.ast.nodes[R.stages[2]].position))]
        return Last.monad(Middle.monad(First.monad(x)))
    else:
        var n = len(x.float_values)
        var values = List[Float64](length=n, fill=0.0)
        var src = x.float_values.unsafe_ptr()
        var dst = values.unsafe_ptr()
        comptime if schedule == Schedule.unchecked:
            for i in range(n):
                dst[unsafe_offset=i] = R.point[2](R.point[1](R.point[0](src[unsafe_offset=i])))
            return Noun.from_owned_float64(values^)
        var tile = max(n, 1) if schedule == Schedule.split else 64
        for start in range(0, n, tile):
            var end = min(start + tile, n)
            for i in range(start, end):
                dst[unsafe_offset=i] = R.point[1](R.point[0](src[unsafe_offset=i]))
            for i in range(start, end):
                dst[unsafe_offset=i] = R.point[2](dst[unsafe_offset=i])
        return Noun.from_owned_float64(values^)


def check[source: StringLiteral](x: Noun) raises:
    var want = evaluate[source, Schedule.eager](x)
    comptime for schedule in range(1, 6):
        var got = evaluate[source, schedule](x)
        assert_true(got.dtype == want.dtype)
        assert_equal(got.dims(), want.dims())
        for i in range(len(want.float_values)):
            assert_equal(bitcast[DType.uint64](got.float_values[i]), bitcast[DType.uint64](want.float_values[i]))


def measure[source: StringLiteral, schedule: Int](mut x: Noun, seed: Int, domain: Int, block: Int, reps: Int) raises:
    var warm = evaluate[source, schedule](x)
    keep(warm.float_values.unsafe_ptr())
    var sink: Float64 = 0.
    var cpu_start = external_call["clock", Int]()
    var start = perf_counter_ns()
    for rep in range(reps):
        x.float_values[0] = Float64((rep % 37) + 1) / 31.
        var result = evaluate[source, schedule](x)
        keep(result.float_values.unsafe_ptr())
        sink += result.float_values[0]
    var elapsed = perf_counter_ns() - start
    var cpu = external_call["clock", Int]() - cpu_start
    print(source, seed, domain, x.length(), block, schedule, reps, elapsed, cpu, bitcast[DType.uint64](sink), sep=",")


def trial[source: StringLiteral](seed: Int, timed: Bool, domain: Int) raises:
    var special = Noun(List[Float64]([-0., 0., -1., 1., 5.e-324, -5.e-324, -1.e16, 1.e16,
        inf[DType.float64](), -inf[DType.float64](), bitcast[DType.float64](UInt64(0x7ff8000000001234)),
        bitcast[DType.float64](UInt64(0xfff8000000005678)), bitcast[DType.float64](UInt64(0x7ff0000000001357))]))
    check[source](special)
    for n in [0, 1, 31, 129, 4096, 32768, 65539]:
        var values = List[Float64](capacity=n)
        for i in range(n):
            var v = Float64((i * 17 + seed) % 1021 - 513) / 27.
            if domain == 3:
                v = Float64((i * 13 + seed) % 509 - 217) / 11.
            elif domain == 1:
                v = v / 1024.
            elif domain == 2:
                v = v * 1.e14
            values.append(v)
        var x = Noun.from_owned_float64(values^)
        check[source](x)
        if timed and n in (129, 4096, 32768, 65539):
            var reps = max(10, 900000 // n)
            for block in range(12):
                for offset in range(6):
                    var plan = (seed + block // 2 + (offset if block % 2 == 0 else 5 - offset)) % 6
                    comptime for schedule in range(6):
                        if plan == schedule:
                            measure[source, schedule](x, seed, domain, block, reps)


def main() raises:
    var args = argv()
    var timed = len(args) > 1
    var seed = Int(args[1]) if timed else 0
    var domain = Int(args[2]) if timed else 0
    print("source,seed,domain,n,block,schedule,reps,total_ns,cpu_ticks,sink")
    trial["numpy.cos of (numpy.absolute of numpy.sin)"](seed, timed, domain)
    trial["numpy.sin of (numpy.absolute of numpy.cos)"](seed, timed, domain)
    if domain == 3 or not timed:
        trial["numpy.absolute of (numpy.sqrt of numpy.absolute)"](seed, timed, domain)
    if domain != 2:
        trial["numpy.log1p of (numpy.absolute of numpy.expm1)"](seed, timed, domain)
    trial["numpy.sqrt of (numpy.absolute of numpy.sin)"](seed, timed, domain)
