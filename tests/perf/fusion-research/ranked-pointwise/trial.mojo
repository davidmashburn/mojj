"""Counterbalance public Expr, separately materialized words and a direct scalar loop."""
from std.benchmark import keep
from std.ffi import external_call
from std.math import sqrt
from std.memory import bitcast
from std.sys import argv
from std.time import perf_counter_ns
from mojj import Expr, Noun
from mojj._float64 import _rounded_product
from replay import affine, eager, odds, roots, same, trig


struct Schedule:
    comptime eager_words = 0
    comptime public_expr = 1
    comptime direct_loop = 2


@always_inline
def scalar[phrase: StringLiteral](v: Float64) -> Float64:
    comptime if phrase == affine:
        return _rounded_product(10.0, v) - 1.0
    elif phrase == roots:
        return abs(sqrt(abs(v)))
    elif phrase == trig:
        return external_call["cos", Float64](abs(external_call["sin", Float64](v)))
    else:
        comptime assert phrase == odds
        return 1.0 / (1.0 + external_call["exp", Float64](-(v + 0.25)))


@no_inline
def evaluate[phrase: StringLiteral, schedule: Int](y: Noun) raises -> Noun:
    comptime if schedule == Schedule.public_expr:
        return Expr[phrase].monad(y)
    elif schedule == Schedule.eager_words:
        return eager[phrase](y)
    else:
        if y.is_scalar():
            return Noun(scalar[phrase](y.float_value))
        var n = len(y.float_values)
        var atoms = List[Float64](length=n, fill=0.)
        var source = y.float_values.unsafe_ptr()
        var target = atoms.unsafe_ptr()
        for i in range(n):
            target[unsafe_offset=i] = scalar[phrase](source[unsafe_offset=i])
        var result = Noun.from_owned_float64(atoms^)
        if y.rank > 1:
            result.set_shape(y._dimensions)
        return result^


def measure[phrase: StringLiteral, schedule: Int](mut y: Noun, seed: Int, block: Int, reps: Int) raises:
    var warm = evaluate[phrase, schedule](y)
    keep(warm.float_values.unsafe_ptr())
    var n = y.length()
    var sink: UInt64 = 0
    var cpu_start = external_call["clock", Int]()
    var start = perf_counter_ns()
    for rep in range(reps):
        var first = Float64((rep + seed) % 37 - 15) / 31.
        if y.is_scalar():
            y.float_value = first
        elif n:
            y.float_values[0] = first
        var result = evaluate[phrase, schedule](y)
        keep(result.float_values.unsafe_ptr())
        if y.is_scalar():
            sink ^= bitcast[DType.uint64](result.float_value)
        elif n:
            sink ^= bitcast[DType.uint64](result.float_values[rep % n])
        else:
            sink ^= UInt64(result.rank)
    var ns = perf_counter_ns() - start
    print(phrase, seed, y.rank, n, block, schedule, reps, ns,
          external_call["clock", Int]() - cpu_start, sink, sep=",")


def input(dims: List[Int], seed: Int) raises -> Noun:
    var count = 1
    for extent in dims:
        count *= extent
    if not len(dims):
        return Noun(Float64(seed) / 37.)
    var atoms = List[Float64](capacity=count)
    var state = UInt64(seed)
    for i in range(count):
        state = state * 6364136223846793005 + 1442695040888963407
        var u = Float64(state >> 11) * (1.0 / 9007199254740992.0)
        var span = Float64(0.03125 if seed % 3 == 0 else (1.75 if seed % 3 == 1 else 720.0))
        atoms.append((u - 0.5) * span)
    var y = Noun.from_owned_float64(atoms^)
    y.set_shape(dims)
    return y^


def trial[phrase: StringLiteral](mut y: Noun, seed: Int, blocks: Int) raises:
    var eager_y = evaluate[phrase, Schedule.eager_words](y)
    same(evaluate[phrase, Schedule.public_expr](y), eager_y)
    same(evaluate[phrase, Schedule.direct_loop](y), eager_y)
    var reps = max(3, min(3000, 80000 // max(1, y.length())))
    for block in range(blocks):
        for offset in range(3):
            var order = (seed + block // 2 + (offset if block % 2 == 0 else 2 - offset)) % 3
            comptime for schedule in range(3):
                if order == schedule:
                    measure[phrase, schedule](y, seed, block, reps)


def main() raises:
    var args = argv()
    var seed = Int(args[1]) if len(args) > 1 else 143
    var blocks = Int(args[2]) if len(args) > 2 else 0
    var high = List[Int](length=64, fill=1)
    high[0] = 32
    high[63] = 1027
    var empty = List[Int](length=64, fill=2)
    empty[22] = 0
    print("phrase,seed,rank,n,block,schedule,reps,ns,cpu_ticks,sink")
    for dims in [List[Int](), List[Int]([2, 3]), List[Int]([7, 17, 5]),
                 List[Int]([128, 255]), List[Int]([3, 17, 19, 67]), high^, empty^]:
        var y = input(dims, seed)
        trial[affine](y, seed, blocks)
        trial[roots](y, seed, blocks)
        trial[trig](y, seed, blocks)
        trial[odds](y, seed, blocks)
