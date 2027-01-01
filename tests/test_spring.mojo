"""Compiled Poem checks for the independent smooth spring example."""

from std.math import cos, sin, sqrt
from std.testing import assert_equal, assert_true
from mojj import Expr, Noun
from mojj.stats import paired_moments


comptime DELTA = "(behead minus curtail)"
comptime TENSION = "(((identity append 0:) minus (0: append identity)) of " + DELTA + ")"


struct Verlet[dt: StringLiteral, force: StringLiteral]:
    comptime scale = "(" + Self.dt + " times identity)"
    comptime kick = "(head laminate (tail plus (halve of " + Self.scale + " of " + Self.force + " of head)))"
    comptime drift = "((head plus (" + Self.scale + " of tail)) laminate tail)"
    comptime step = "(" + Self.kick + " of " + Self.drift + " of " + Self.kick + ")"


comptime STEP = Verlet["0.1", "minus"].step
comptime RECORD = "(identity append (" + STEP + " of tail))"


def close(actual: Float64, expected: Float64, tol: Float64 = 1e-12) raises:
    assert_true(abs(actual - expected) < tol)


def error(state: Noun) raises -> Float64:
    var data = state.as_floats()
    var dq = data[0] - cos(Float64(1))
    var dv = data[1] + sin(Float64(1))
    return sqrt(dq * dq + dv * dv)


def oscillator(initial: Noun) raises:
    var first = Expr[STEP].monad(initial).as_floats()
    close(first[0], 0.995)
    close(first[1], -0.09975)
    var ten = Expr[STEP + " repeat 10"].monad(initial)
    close(ten.as_floats()[0], 0.5399512509335086)
    close(ten.as_floats()[1], -0.8406435124348495)
    var fine = Expr[Verlet["0.05", "minus"].step + " repeat 20"].monad(initial)
    var coarse_error = error(ten)
    var fine_error = error(fine)
    close(coarse_error, 0.000899, 1e-6)
    close(fine_error, 0.000225, 1e-6)
    close(coarse_error / fine_error, 4., 0.02)
    var back = Expr[Verlet["_0.1", "minus"].step + " repeat 10"].monad(ten)
    close(back.as_floats()[0], 1.)
    close(back.as_floats()[1], 0.)
    var peak = Float64(0)
    var state = initial.copy()
    for _ in range(1000):
        state = Expr[STEP].monad(state)
        assert_equal(state.dims(), [2])
        var energy_ratio = Expr["identity dot identity"].monad(state).as_float()
        peak = max(peak, abs(energy_ratio - 1))
    assert_true(peak < 0.003)
    print("state errors", coarse_error, fine_error, "peak relative energy error", peak)


def chain() raises:
    comptime kick = Expr[Verlet["0.1", TENSION].kick]
    comptime drift = Expr[Verlet["0.1", TENSION].drift]
    var state = Expr["1.0 0.0 0.0 laminate 0.0 0.0 0.0"].value()
    assert_equal(state.dims(), [2, 3])
    var first = Expr[TENSION + " of head"].monad(state)
    assert_equal(first.as_floats(), [-1., 1., 0.])
    for _ in range(100):
        var half = kick.monad(state)
        assert_equal(half.dims(), [2, 3])
        var moved = drift.monad(half)
        assert_equal(moved.dims(), [2, 3])
        state = kick.monad(moved)
        assert_equal(state.dims(), [2, 3])
        close(Expr["sum of " + TENSION + " of head"].monad(state).as_float(), 0.)
        close(Expr["sum of tail"].monad(state).as_float(), 0.)
        close(Expr["sum of head"].monad(state).as_float(), 1.)


def fit[dt: StringLiteral](positions: Noun) raises -> Float64:
    comptime acceleration = "((" + DELTA + " of " + DELTA + ") divide (square of (" + dt + " times identity) of 1:))"
    var samples = Expr["(behead of curtail) laminate " + acceleration].monad(positions)
    var n = positions.length() - 2
    assert_equal(samples.dims(), [2, n])
    var x = Expr["head"].monad(samples).as_floats()
    var y = Expr["tail"].monad(samples).as_floats()
    for i in range(n):
        assert_equal(x[i], positions.at(i + 1).as_float())
    var line = paired_moments(x, y).fit()
    close(line.intercept, 0., 1e-11)
    var centered = Expr["(identity minus mean) rank 1"].monad(samples)
    var slope = Expr["(head dot tail) divide (head dot head)"].monad(centered).as_float()
    close(slope, line.slope)
    return slope


def history(initial: Noun) raises:
    var start = Expr["laminate"].monad(initial)
    var zero = Expr[RECORD + " repeat 0"].monad(start)
    assert_equal(zero.dims(), [1, 2])
    assert_equal(zero.as_floats(), initial.as_floats())
    var trace = Expr[RECORD + " repeat 10"].monad(start)
    assert_equal(trace.dims(), [11, 2])
    var last = Expr[STEP + " repeat 10"].monad(initial)
    assert_equal(Expr["tail"].monad(trace).as_floats(), last.as_floats())
    var slope = fit["0.1"](Expr["head of transpose"].monad(trace))
    close(slope, -1.)
    var coarse = fit["0.1"](Expr["numpy.cos 0.1 times iota 11"].value())
    var fine = fit["0.05"](Expr["numpy.cos 0.05 times iota 21"].value())
    close(coarse, -4 * sin(Float64(0.05)) ** 2 / 0.01)
    close(fine, -4 * sin(Float64(0.025)) ** 2 / 0.0025)
    close((1 + coarse) / (1 + fine), 4., 0.01)
    print("fitted slopes, Verlet and two cosine intervals", slope, coarse, fine)


def main() raises:
    var initial = Expr["1.0 0.0"].value()
    oscillator(initial)
    chain()
    history(initial)
