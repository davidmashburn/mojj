"""Evaluate written neighbor expressions and compare cancellation order."""
from mojj import Noun, Expr
from mojj._session import Session, evaluate
from inspector import inspect
from std.sys import argv
from std.testing import assert_equal, assert_raises


# PROGRAMS


def compare(name: String, written: Noun, default_result: Noun) raises:
    assert_equal(written.dims(), default_result.dims())
    if written.is_scalar():
        assert_equal(written.as_float(), default_result.as_float())
        print(name, written.as_float())
    else:
        assert_equal(written.as_floats(), default_result.as_floats())
        print(name, written.as_floats())


def read(samples: Noun) raises:
    var env = Session()
    env.assign("samples", samples.copy())
    print("input", samples.as_floats())
    # RESULTS


def main() raises:
    var args = argv()
    if len(args) > 1:
        for j in range(1, len(args)):
            inspect(args[j])
        return
    read(Expr[SAMPLES].value())
    read(Noun(List[Float64]([-5.0, -1.0, 5.0, 2.0, 1.0, 2.0, -5.0, 1.0])))
    var count = 1
    for length in range(6):
        for code in range(count):
            var digits = code
            var values = List[Float64](length=length, fill=0.0)
            for j in reversed(range(length)):
                values[j] = Float64(digits % 3 - 1)
                digits //= 3
            read(Noun(values))
        count *= 3
    var env = Session()
    env.assign("samples", Noun(List[Float64]([1.0, 1e16, 2.0])))
    var written = evaluate[CANCEL, False](env)
    var endpoints = evaluate[ENDPOINTS, False](env)
    compare("witness", written, evaluate[CANCEL](env))
    print("endpoints", endpoints.as_floats())
    assert_equal(written.as_floats(), List[Float64]([2.0]))
    assert_equal(endpoints.as_floats(), List[Float64]([1.0]))
    env.assign("samples", Noun(List[Int]([Int.MAX, 1, Int.MAX])))
    with assert_raises(contains="Int overflow in addition"):
        _ = evaluate[CANCEL, False](env)
    with assert_raises(contains="Int overflow in addition"):
        _ = evaluate[CANCEL](env)
    assert_equal(evaluate[ENDPOINTS, False](env).as_ints(), List[Int]([0]))
    print("overflow verified")
