"""Separate preparation from evaluation; consume the same varying scalar inputs."""

from mojj import Expr
from mojj._float64 import _rounded_product
from mojj.polynomial import CheckedPolynomial
from std.benchmark import keep
from std.sys import argv
from std.testing import assert_equal
from std.time import perf_counter_ns
from cases import DIFFERENCE, NEAR_ROOT


struct Arm(ImplicitlyCopyable, Equatable):
    var code: Int

    def __init__(out self, code: Int):
        self.code = code

    comptime SOURCE = Self(0)
    comptime HORNER = Self(1)
    comptime HAND = Self(2)

    def __eq__(self, other: Self) -> Bool:
        return self.code == other.code

    def __ne__(self, other: Self) -> Bool:
        return not self == other


@no_inline
def source_value[phrase: StringLiteral](x: Float64) raises -> Float64:
    return Expr[phrase].apply(x)


@no_inline
def horner_value(p: CheckedPolynomial, x: Float64) -> Float64:
    return p.evaluate(x)


@no_inline
def hand_value[near_root: Bool](x: Float64) -> Float64:
    comptime if near_root:
        var d = x - 1.0
        var d2 = _rounded_product(d, d)
        var d4 = _rounded_product(d2, d2)
        var d8 = _rounded_product(d4, d4)
        var d16 = _rounded_product(d8, d8)
        return _rounded_product(d16, d4)
    else:
        return _rounded_product(2.0, x) + 1.0


@no_inline
def prepare(source: String) raises -> CheckedPolynomial:
    return CheckedPolynomial(source)


@no_inline
def differentiate(p: CheckedPolynomial) raises -> CheckedPolynomial:
    return p.derivative()


def input_value[near_root: Bool](i: Int) -> Float64:
    comptime if near_root:
        return 1.0 + Float64(i % 8 + 1) / 1024.0
    else:
        return Float64(i % 257 - 128) / 16.0


def timed[phrase: StringLiteral, near_root: Bool, arm: Arm](p: CheckedPolynomial, count: Int) raises -> Tuple[Int, Float64]:
    var sink: Float64 = 0
    var start = perf_counter_ns()
    for i in range(count):
        var x = input_value[near_root](i)
        var value: Float64
        comptime if arm == Arm.SOURCE:
            value = source_value[phrase](x)
        elif arm == Arm.HORNER:
            value = horner_value(p, x)
        else:
            value = hand_value[near_root](x)
        keep(value)
        sink += value
    return (Int(perf_counter_ns() - start), sink)


def run[phrase: StringLiteral, near_root: Bool](name: String, reps: Int, rounds: Int) raises:
    # First-use timing excludes compilation and process startup. It includes
    # parsing/extraction plus one evaluation, with no earlier polynomial object.
    var start = perf_counter_ns()
    var polynomial = prepare(String(phrase))
    var value = polynomial.evaluate(input_value[near_root](0))
    keep(value)
    print(name, "cold", 0, 1, Int(perf_counter_ns() - start), value, sep=",")
    var error: Float64 = 0
    for i in range(257):
        var x = input_value[near_root](i)
        var source = source_value[phrase](x)
        assert_equal(source, hand_value[near_root](x))
        comptime if not near_root:
            assert_equal(polynomial.evaluate(x), source)
        error = max(error, abs(polynomial.evaluate(x) - source))
    print(name, "horner_abs_error", 0, 257, 0, error, sep=",")
    for sample in range(rounds):
        start = perf_counter_ns()
        var sink: Float64 = 0
        for _ in range(reps):
            var p = prepare(String(phrase))
            var v = p.evaluate(0.0)
            keep(v)
            sink += v
        print(name, "extract", sample, reps, Int(perf_counter_ns() - start), sink, sep=",")
        start = perf_counter_ns()
        sink = 0
        for _ in range(reps):
            var derivative = differentiate(polynomial)
            var v = derivative.evaluate(0.0)
            keep(v)
            sink += v
        print(name, "derivative", sample, reps, Int(perf_counter_ns() - start), sink, sep=",")
        for count in [1, 16, 256, 4096, 65536]:
            # Alternate ordering to reduce consistent first/last-arm bias.
            if sample % 2 == 0:
                var source = timed[phrase, near_root, Arm.SOURCE](polynomial, count)
                print(name, "source", sample, count, source[0], source[1], sep=",")
            var horner = timed[phrase, near_root, Arm.HORNER](polynomial, count)
            print(name, "horner", sample, count, horner[0], horner[1], sep=",")
            var hand = timed[phrase, near_root, Arm.HAND](polynomial, count)
            print(name, "hand", sample, count, hand[0], hand[1], sep=",")
            if sample % 2 == 1:
                var source = timed[phrase, near_root, Arm.SOURCE](polynomial, count)
                print(name, "source", sample, count, source[0], source[1], sep=",")


def main() raises:
    var args = argv()
    var reps = Int(args[1]) if len(args) > 1 else 200
    var rounds = Int(args[2]) if len(args) > 2 else 7
    print("case,arm,sample,count,total_ns,sink")
    run[DIFFERENCE, False]("difference", reps, rounds)
    run[NEAR_ROOT, True]("near-root", reps, rounds)
