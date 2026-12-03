"""Replay and time adjacent Float64 reductions against materialized verbs and direct loops."""
from std.benchmark import keep
from std.math import inf
from std.memory import bitcast
from std.sys import argv
from std.testing import assert_equal, assert_true
from std.time import perf_counter_ns

from mojj import Expr, Noun
from mojj.nouns import NounDType
from mojj._float64 import _rounded_intermediate
from mojj.arrays import Curtail, Drop
from mojj.predicates import MatchHalve
from mojj.real_verbs import MagnitudeResidue
from mojj.verbs import Insert, Minus, Plus

comptime AREA = 0
comptime VARIATION = 1
comptime ABS_SUM = 2
comptime EXPR = 0
comptime MATERIALIZED = 1
comptime DIRECT = 2

def mapped[phrase: Int](x: Noun, i: Int) -> Float64:
    comptime if phrase == AREA:
        return _rounded_intermediate((x.float_values[i + 1] + x.float_values[i]) * 0.5)
    else:
        var v = x.float_values[i]
        comptime if phrase == VARIATION:
            v = x.float_values[i + 1] - v
        return -v if v < 0.0 else v

@no_inline
def evaluate[phrase: Int, method: Int](x: Noun) raises -> Noun:
    comptime if method == EXPR:
        comptime if phrase == AREA:
            return Expr["sum of halve of (behead plus curtail)"].monad(x)
        elif phrase == VARIATION:
            return Expr["sum of abs of (behead minus curtail)"].monad(x)
        else:
            return Expr["sum of abs"].monad(x)
    elif method == MATERIALIZED:
        comptime if phrase == AREA:
            var neighbors = Plus.dyad(Drop.monad(x), Curtail.monad(x))
            return Insert[Plus].monad(MatchHalve.monad(neighbors))
        elif phrase == VARIATION:
            var deltas = Minus.dyad(Drop.monad(x), Curtail.monad(x))
            return Insert[Plus].monad(MagnitudeResidue.monad(deltas))
        else:
            return Insert[Plus].monad(MagnitudeResidue.monad(x))
    else:
        var n = x.length()
        comptime if phrase != ABS_SUM:
            n -= 1
        if n <= 0:
            return Noun(Float64(0))
        var total = mapped[phrase](x, n - 1)
        for i in range(n - 2, -1, -1):
            total = mapped[phrase](x, i) + total
        return Noun(total)

def check[phrase: Int](x: Noun, sample_id: Int) raises:
    var oracle = evaluate[phrase, MATERIALIZED](x)
    var expr = evaluate[phrase, EXPR](x)
    var hand = evaluate[phrase, DIRECT](x)
    assert_true(oracle.dtype == NounDType.FLOAT64 and expr.dtype == oracle.dtype and hand.dtype == oracle.dtype)
    assert_equal(oracle.rank, 0)
    assert_equal(expr.rank, oracle.rank)
    assert_equal(hand.rank, oracle.rank)
    var bits = bitcast[DType.uint64](oracle.float_value)
    var expr_bits = bitcast[DType.uint64](expr.float_value)
    var hand_bits = bitcast[DType.uint64](hand.float_value)
    if expr_bits != bits or hand_bits != bits:
        print("mismatch", phrase, sample_id, bits, expr_bits, hand_bits, sep=",")
    assert_equal(expr_bits, bits)
    assert_equal(hand_bits, bits)

def check_all(values: List[Float64], sample_id: Int) raises:
    var x = Noun(values)
    comptime for phrase in range(3):
        check[phrase](x, sample_id)

def replay() raises:
    var nan1 = bitcast[DType.float64](UInt64(0x7ff8000000000001))
    var nan2 = bitcast[DType.float64](UInt64(0xfff8000000000002))
    var infinity = inf[DType.float64]()
    var vals = List[Float64]([0., -0., 5e-324, -5e-324, 1., -1., 1e308, -1e308, infinity, -infinity, nan1, nan2])
    var count = 0
    check_all(List[Float64](), count)
    count += 1
    for a in vals:
        check_all(List[Float64]([a]), count)
        count += 1
        for b in vals:
            check_all(List[Float64]([a, b]), count)
            count += 1
            for c in vals:
                check_all(List[Float64]([a, b, c]), count)
                count += 1
    check_all(List[Float64]([2e16, 0., 2., -2., -2e16]), count)
    check_all(List[Float64]([0., 5e-324, 5e-324, 1e-323]), count + 1)
    check_all(List[Float64]([1., 2., 5., 4.]), count + 2)
    print("replay vectors", count + 3, "phrases", 3)

def run_batch[phrase: Int, method: Int](mut x: Noun, reps: Int) raises -> Tuple[Int, Float64]:
    var sink: Float64 = 0
    var start = perf_counter_ns()
    for i in range(reps):
        x.float_values[0] = Float64(i % 16) - 4
        var value = evaluate[phrase, method](x).float_value
        keep(value)
        sink += value
    return (Int(perf_counter_ns() - start), sink)

def measure[phrase: Int, method: Int](mut x: Noun) raises:
    var reps = 16
    var elapsed = run_batch[phrase, method](x, reps)[0]
    while elapsed < 1_000_000:
        reps *= 2
        elapsed = run_batch[phrase, method](x, reps)[0]
    reps = max(16, 16 * ((8_000_000 * reps) // (elapsed * 16)))
    var sample = run_batch[phrase, method](x, reps)
    print(phrase, x.length(), method, reps, sample[0], sample[1] / Float64(reps), sep=",")

def block[phrase: Int](mut x: Noun, order: String) raises:
    for char in order:
        if char == "0":
            measure[phrase, EXPR](x)
        elif char == "1":
            measure[phrase, MATERIALIZED](x)
        else:
            measure[phrase, DIRECT](x)

def main() raises:
    var args = argv()
    if len(args) == 1:
        replay()
        return
    var phrase = Int(args[1])
    var n = Int(args[2])
    var values = List[Float64](capacity=n)
    for i in range(n):
        values.append(Float64((i * 31 + 2) % 43 - 21) / 8)
    var x = Noun.from_owned_float64(values^)
    if phrase == AREA:
        block[AREA](x, args[3])
    elif phrase == VARIATION:
        block[VARIATION](x, args[3])
    else:
        block[ABS_SUM](x, args[3])
