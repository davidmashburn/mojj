"""Time the missing suffix case against generic and direct right-fold paths."""

from std.benchmark import keep
from std.testing import assert_equal
from std.time import perf_counter_ns
from mojj import Expr, Noun
from mojj.array_modifiers import Suffix
from mojj.verbs import Insert, Plus


def direct(y: Noun) -> Noun:
    var n = y.length()
    var result = List[Float64](length=n, fill=0.0)
    if n:
        var total = y.float_values[n - 1]
        result[n - 1] = total
        for i in range(n - 2, -1, -1):
            total = y.float_values[i] + total
            result[i] = total
    return Noun.from_owned_float64(result^)


def sample[generic: Bool, hand: Bool](mut y: Noun, reps: Int) raises -> Float64:
    var checksum: Float64 = 0
    var start = perf_counter_ns()
    for i in range(reps):
        y.float_values[y.length() - 1] = Float64(i % 17)
        keep(y.float_values.unsafe_ptr())
        var result: Noun
        comptime if generic:
            result = Suffix[Insert[Plus]].monad(y)
        elif hand:
            result = direct(y)
        else:
            result = Expr["sum suffix"].monad(y)
        keep(result.float_values.unsafe_ptr())
        checksum += result.float_values[i % y.length()]
    var elapsed = perf_counter_ns() - start
    keep(checksum)
    return Float64(elapsed) / Float64(reps)


def main() raises:
    var values = List[Float64]()
    for i in range(1024):
        values.append(Float64(i % 13 - 6) / 11.0)
    var y = Noun.from_owned_float64(values^)
    var expected = direct(y)
    assert_equal(Expr["sum suffix"].monad(y).float_values, expected.float_values)
    assert_equal(Suffix[Insert[Plus]].monad(y).float_values, expected.float_values)
    print("generic_ns,optimized_ns,hand_ns")
    for block in range(9):
        var generic: Float64
        var optimized: Float64
        var hand: Float64
        if block % 2 == 0:
            generic = sample[True, False](y, 5)
            optimized = sample[False, False](y, 1024)
            hand = sample[False, True](y, 1024)
        else:
            hand = sample[False, True](y, 1024)
            optimized = sample[False, False](y, 1024)
            generic = sample[True, False](y, 5)
        print(generic, optimized, hand, sep=",")
