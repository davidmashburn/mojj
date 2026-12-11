"""Evaluate real checked scalar phrases and the extractor's Horner path.

Input: decimal Int64 values, one per line. Output: TSV with complete results,
including native error text. Expectations live in the independent Python oracle.
"""
from std.sys import argv
from std.testing import assert_equal, assert_true

import mojj as jj
from mojj._session import Session, evaluate
from mojj.polynomial import CheckedPolynomial
from mojj.nouns import NounDType
from phrases import SOURCE, SIMPLIFIED, SOURCE_LOW, SOURCE_HIGH

comptime OK = "ok:"
comptime ERROR = "error:"


def attempt[source: StringLiteral](env: Session) -> String:
    try:
        var result = evaluate[source](env)
        assert_true(result.dtype == NounDType.INT)
        assert_true(result.is_scalar())
        return OK + String(result.as_int())
    except error:
        return ERROR + String(error)


def extracted(p: CheckedPolynomial, x: Int) -> String:
    try:
        return OK + String(p.evaluate_int(x))
    except error:
        return ERROR + String(error)


def main() raises:
    assert_equal(Int.MIN, -9223372036854775808)
    assert_equal(Int.MAX, 9223372036854775807)
    var polynomial = CheckedPolynomial(SOURCE)
    assert_equal(polynomial.source(), String(SOURCE))
    assert_equal(polynomial.coefficients(), List[Int]([1, 2]))
    var args = argv()
    var content: String
    with open(args[1], "r") as inputs:
        content = inputs.read()
    for row in content.split("\n"):
        if row == "":
            continue
        var x = Int(String(row))
        var env = Session()
        env.assign("x", jj.Noun(x))
        var authored = attempt[SOURCE](env)
        var horner = extracted(polynomial, x)
        var simplified = attempt[SIMPLIFIED](env)
        # Trial-only dispatch: an arithmetic guard with fallback to the same
        # source path, not a catch-all replacement or an optimizer change.
        var fallback: String
        if SOURCE_LOW <= x and x <= SOURCE_HIGH:
            fallback = extracted(polynomial, x)
        else:
            fallback = attempt[SOURCE](env)
        var plus_one = attempt["x + 1"](env)
        var left_product = attempt["(x + 1) * (x + 1)"](env)
        var right_product = attempt["x * x"](env)
        print(x, authored, horner, simplified, fallback, plus_one,
              left_product, right_product, sep="\t")
    print("PASS native checked polynomial paths")
