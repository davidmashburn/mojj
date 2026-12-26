"""Public Expr compositions versus their independent typed, materialized steps.

Build from the repository root (choose the desired source revision with -I):
  pixi run mojo build --fp-mode contract=off -I src \
    tests/perf/phrase-optimizer/compositions.mojo -o /tmp/compositions
  /tmp/compositions > /tmp/compositions.csv

Finite Float64 vectors only. Every timed variation is bit-checked before timing.
Nine alternating blocks, full 17-variation cycles, calibrated ~2 ms batches.
Zero-duration calibration batches retry with larger whole cycles, at most five
attempts. Timed samples and numeric failures are never retried.
Times include mutation, input/output DCE guards, scalar consumption, and the
same no-inline wrapper boundary. They measure Expr.monad/dyad, not Expr.reduce.
"""

from std.benchmark import keep
from std.collections import List
from std.math import isfinite
from std.memory import bitcast
from std.testing import assert_equal
from std.time import perf_counter_ns

from mojj import Expr, Noun
from mojj.verbs import Divide, Insert, Minus, Plus, Right, Root, Squared, Tally, Times


struct Case:
    comptime RMS_SQUARE = 0
    comptime RMS_REFLEX = 1
    comptime CENTERED_SQUARE = 2
    comptime SUM_PLUS_REFLEX = 3
    comptime SUM_SQUARE_CONTROL = 4
    comptime DYAD_SQUARE_DIFFERENCE = 5


comptime VARIATIONS = 17
comptime BLOCKS = 9
comptime TARGET_NS = 2_000_000


def typed_mean(x: Noun) raises -> Noun:
    # The written mean is the fork (sum divide tally), not a reassociated sum.
    return Divide.dyad(Insert[Plus].monad(x), Tally.monad(x))


@no_inline
def invoke[compiled: Bool, case_id: Int](x: Noun, y: Noun) raises -> Float64:
    comptime if compiled:
        comptime if case_id == Case.RMS_SQUARE:
            return Expr["sqrt of mean of square"].monad(x).as_float()
        elif case_id == Case.RMS_REFLEX:
            return Expr["sqrt of mean of (times reflex)"].monad(x).as_float()
        elif case_id == Case.CENTERED_SQUARE:
            return Expr["mean of square of (identity minus mean)"].monad(x).as_float()
        elif case_id == Case.SUM_PLUS_REFLEX:
            return Expr["sum of (plus reflex)"].monad(x).as_float()
        elif case_id == Case.SUM_SQUARE_CONTROL:
            return Expr["sum of square"].monad(x).as_float()
        else:
            return Expr["sum of (times reflex) of minus"].dyad(x, y).as_float()
    else:
        comptime if case_id == Case.RMS_SQUARE:
            var mapped = Squared.monad(x)
            return Root.monad(typed_mean(mapped)).as_float()
        elif case_id == Case.RMS_REFLEX:
            var mapped = Times.dyad(x, x)
            return Root.monad(typed_mean(mapped)).as_float()
        elif case_id == Case.CENTERED_SQUARE:
            var original = Right.monad(x)
            var average = typed_mean(x)
            var centered = Minus.dyad(original, average)
            var mapped = Squared.monad(centered)
            return typed_mean(mapped).as_float()
        elif case_id == Case.SUM_PLUS_REFLEX:
            var mapped = Plus.dyad(x, x)
            return Insert[Plus].monad(mapped).as_float()
        elif case_id == Case.SUM_SQUARE_CONTROL:
            var mapped = Squared.monad(x)
            return Insert[Plus].monad(mapped).as_float()
        else:
            var difference = Minus.dyad(x, y)
            var mapped = Times.dyad(difference, difference)
            return Insert[Plus].monad(mapped).as_float()


def vary(mut x: Noun, mut y: Noun, variant: Int):
    var last = x.length() - 1
    x.float_values[0] = Float64(variant - 8) / 13.0
    x.float_values[last] = Float64(2 * variant - 15) / 17.0
    y.float_values[0] = Float64(variant - 5) / 19.0
    y.float_values[last] = Float64(3 * variant - 19) / 23.0


def sample[compiled: Bool, case_id: Int, calibration: Bool = False](
    mut x: Noun, mut y: Noun, reps: Int,
) raises -> Float64:
    var sink = Float64(0)
    var start = perf_counter_ns()
    for i in range(reps):
        vary(x, y, i % VARIATIONS)
        keep(x.float_values.unsafe_ptr())
        keep(y.float_values.unsafe_ptr())
        var result = invoke[compiled, case_id](x, y)
        keep(result)
        sink += result
    var elapsed = Float64(perf_counter_ns() - start)
    keep(sink)
    if not isfinite(sink) or elapsed < 0 or (elapsed == 0 and not calibration):
        raise Error("Nonfinite benchmark sink or unresolved timer")
    return elapsed


def repetitions(elapsed: Float64, calibration_reps: Int) -> Int:
    var estimate = Int(Float64(TARGET_NS * calibration_reps) / elapsed)
    return (max(VARIATIONS, min(100_000, estimate)) // VARIATIONS) * VARIATIONS


def calibrate[compiled: Bool, case_id: Int](mut x: Noun, mut y: Noun) raises -> Int:
    var reps = VARIATIONS
    for attempt in range(5):
        var elapsed = sample[compiled, case_id, True](x, y, reps)
        if elapsed > 0:
            return repetitions(elapsed, reps)
        print("# calibration_retry", case_id, x.length(), compiled, attempt + 1, reps, sep=",")
        reps *= 4
    raise Error("Calibration timer unresolved after five whole-cycle batches")


def run[case_id: Int](name: String, n: Int) raises:
    var xs = List[Float64](length=n, fill=0.0)
    var ys = List[Float64](length=n, fill=0.0)
    for i in range(n):
        xs[i] = Float64((i * 37) % 127 - 63) / 29.0
        ys[i] = Float64((i * 19) % 109 - 54) / 31.0
    var x = Noun.from_owned_float64(xs^)
    var y = Noun.from_owned_float64(ys^)
    for variant in range(VARIATIONS):
        vary(x, y, variant)
        var expected = invoke[False, case_id](x, y)
        var actual = invoke[True, case_id](x, y)
        assert_equal(bitcast[DType.uint64](actual), bitcast[DType.uint64](expected))
    print("# bitcheck", name, n, VARIATIONS, "PASS", sep=",")

    var typed_reps = calibrate[False, case_id](x, y)
    var expr_reps = calibrate[True, case_id](x, y)
    for block in range(BLOCKS):
        var typed_elapsed: Float64
        var expr_elapsed: Float64
        var first = "typed"
        if block % 2 == 0:
            typed_elapsed = sample[False, case_id](x, y, typed_reps)
            expr_elapsed = sample[True, case_id](x, y, expr_reps)
        else:
            first = "expr"
            expr_elapsed = sample[True, case_id](x, y, expr_reps)
            typed_elapsed = sample[False, case_id](x, y, typed_reps)
        print(name, n, block, first, typed_reps, expr_reps,
              typed_elapsed / Float64(typed_reps),
              expr_elapsed / Float64(expr_reps), sep=",")


def main() raises:
    print("case,length,block,first,typed_reps,expr_reps,typed_ns_per_call,expr_ns_per_call")
    for n in [16, 1024, 65536]:
        run[Case.RMS_SQUARE]("rms_square", n)
        run[Case.RMS_REFLEX]("rms_reflex", n)
        run[Case.CENTERED_SQUARE]("centered_square", n)
        run[Case.SUM_PLUS_REFLEX]("sum_plus_reflex", n)
        run[Case.SUM_SQUARE_CONTROL]("sum_square_control", n)
        run[Case.DYAD_SQUARE_DIFFERENCE]("dyad_square_difference", n)
