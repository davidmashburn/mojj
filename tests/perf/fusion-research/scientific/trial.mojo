"""Compare public Expr and separate native words with two legal region schedules."""
from std.benchmark import keep
from std.math import inf, isnan
from std.memory import bitcast
from std.sys import argv
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns
from mojj import (
    Expr, Noun, numpy_absolute, numpy_add, numpy_cos, numpy_diff, numpy_multiply,
    numpy_sin, numpy_subtract, numpy_sum,
)
from mojj.strings import _Verb
from mojj.numpy_unary import UnaryRegistry


comptime chain = "numpy.cos of (numpy.absolute of numpy.sin)"
comptime bound = "(1.75 bind numpy.subtract) of (numpy.sin of (numpy.multiply bind 0.125))"
comptime one = "numpy.diff of numpy.sin"
comptime two = "numpy.diff of ((numpy.add bind 0.25) of (numpy.diff of numpy.sin))"
comptime cheap = "numpy.diff of (numpy.diff of numpy.absolute)"
comptime prior = "numpy.diff of (numpy.diff of (numpy.multiply bind 0.125))"


struct Schedule:
    comptime eager = 0
    comptime expr = 1
    comptime pull = 2
    comptime rolling = 3


def evaluate[source: StringLiteral, schedule: Int](x: Noun) raises -> Noun:
    comptime R = _Verb[source, Expr[source].ast.root].Region
    comptime assert R.supported
    comptime if schedule == Schedule.expr:
        return Expr[source].monad(x)
    elif schedule == Schedule.pull:
        return R.pull(x)
    elif schedule == Schedule.rolling:
        comptime if R.differences == 0:
            return R.pull(x)
        else:
            return R.rolling(x)
    elif source == chain:
        return numpy_cos(numpy_absolute(numpy_sin(x)))
    elif source == bound:
        return numpy_subtract(Noun(1.75), numpy_sin(numpy_multiply(x, Noun(0.125))))
    elif source == one:
        return numpy_diff(numpy_sin(x))
    elif source == two:
        return numpy_diff(numpy_add(numpy_diff(numpy_sin(x)), Noun(0.25)))
    elif source == cheap:
        return numpy_diff(numpy_diff(numpy_absolute(x)))
    elif source == prior:
        return numpy_diff(numpy_diff(numpy_multiply(x, Noun(0.125))))
    else:
        comptime n = R.ast.nodes[R.stages[0]]
        comptime Word = UnaryRegistry.words[UnaryRegistry.index(R.ast.name_at(n.position))]
        var first = numpy_diff(Word.monad(x))
        comptime if R.differences == 2:
            return numpy_diff(first)
        else:
            return first^


def same(got: Noun, want: Noun) raises:
    assert_equal(got.dims(), want.dims())
    assert_true(got.dtype == want.dtype)
    for i in range(want.length()):
        var a = got.at(i).as_float()
        var b = want.at(i).as_float()
        if isnan(b):
            assert_true(isnan(a))
        else:
            assert_equal(bitcast[DType.uint64](a), bitcast[DType.uint64](b))


def check[source: StringLiteral](x: Noun) raises:
    var want = evaluate[source, Schedule.eager](x)
    var total = numpy_sum(want)
    comptime for plan in range(1, 4):
        var got = evaluate[source, plan](x)
        try:
            same(got, want)
            same(numpy_sum(got), total)
        except e:
            print(source, x.length(), plan)
            raise e


def measure[source: StringLiteral, schedule: Int](
    mut x: Noun, reps: Int, block: Int, seed: Int,
) raises:
    var warm = evaluate[source, schedule](x)
    keep(warm.float_values.unsafe_ptr())
    var sink: Float64 = 0
    var start = perf_counter_ns()
    for rep in range(reps):
        x.float_values[0] = Float64(rep % 41 + 1) / 13.0
        var y = evaluate[source, schedule](x)
        keep(y.float_values.unsafe_ptr())
        sink += y.float_values[0]
    print(seed, source, x.length(), block, schedule, reps, perf_counter_ns() - start,
          bitcast[DType.uint64](sink), sep=",")


def trial[source: StringLiteral, positive: Bool = False](seed: Int, timing: Bool) raises:
    var special = Noun(List[Float64]([
        -0., 0., 1., -1., 1.e16, -1.e16, 5e-324, inf[DType.float64](), 2.,
        bitcast[DType.float64](UInt64(0x7ff8000000001234)),
        bitcast[DType.float64](UInt64(0xfff8000000005678)), -inf[DType.float64](),
    ]))
    check[source](special)
    for n in [0, 1, 2, 3, 31, 129, 257, 4096, 32768]:
        var data = List[Float64](capacity=n)
        for i in range(n):
            var v = Float64((i * 13 + seed) % 509 - 217) / 11.
            data.append(abs(v) + 0.125 if positive else v)
        var x = Noun.from_owned_float64(data^)
        check[source](x)
        if timing and n in (31, 257, 4096, 32768):
            var reps = max(24, (180000 if positive else 900000) // n)
            for block in range(8):
                # Rotate initial position across both orders and all schedules.
                for offset in range(4):
                    var plan = ((block // 2) + (offset if block % 2 == 0 else 3 - offset) + seed) % 4
                    comptime for schedule in range(4):
                        if plan == schedule:
                            measure[source, schedule](x, reps, block, seed)


def sweep[name: StringLiteral](seed: Int, timing: Bool) raises:
    trial["numpy.diff of " + name, True](seed, timing)
    trial["numpy.diff of (numpy.diff of " + name + ")", True](seed, timing)


def main() raises:
    var args = argv()
    var timing = len(args) > 1
    var seed = Int(args[1]) if timing else 0
    print("seed,source,n,block,schedule,reps,total_ns,sink")
    if len(args) > 2:
        sweep["numpy.expm1"](seed, timing)
        sweep["numpy.log1p"](seed, timing)
        sweep["numpy.exp"](seed, timing)
        sweep["numpy.log"](seed, timing)
        sweep["numpy.sqrt"](seed, timing)
        sweep["numpy.cos"](seed, timing)
        sweep["numpy.tanh"](seed, timing)
        sweep["scipy.special.expit"](seed, timing)
        return
    trial[chain](seed, timing)
    trial[bound](seed, timing)
    trial[one](seed, timing)
    trial[two](seed, timing)
    trial[cheap](seed, timing)
    trial[prior](seed, timing)
