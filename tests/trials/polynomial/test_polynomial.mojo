"""Handwritten acceptance, checked boundaries, and Float64 contract fixtures."""

import mojj as jj
from mojj._session import Session, assign_phrase, evaluate
from mojj._syntax import parse
from mojj.polynomial import CheckedPolynomial
from std.math import pow
from std.testing import assert_equal, assert_true, assert_raises
from cases import DIFFERENCE, NEAR_ROOT


def test_canonical_and_reuse() raises:
    var p = CheckedPolynomial(DIFFERENCE)
    assert_equal(p.coefficients(), List[Int]([1, 2]))
    assert_equal(p.derivative().coefficients(), List[Int]([2]))
    assert_equal(p.source(), String(DIFFERENCE))
    for x in [-9, -1, 0, 1, 4]:
        assert_equal(p.evaluate_int(x), 1 + 2 * x)
        assert_equal(p.evaluate(Float64(x)), Float64(1 + 2 * x))
        assert_equal(jj.Expr[DIFFERENCE].apply(Float64(x)), p.evaluate(Float64(x)))
    var data = p.coefficients()
    data[0] = 100
    assert_equal(p.coefficients(), List[Int]([1, 2]))
    var q = CheckedPolynomial("3 + ((2 * x) + (5 * (x * x)))")
    assert_equal(q.coefficients(), List[Int]([3, 2, 5]))
    assert_equal(q.derivative().coefficients(), List[Int]([2, 10]))
    assert_equal(q.derivative().derivative().coefficients(), List[Int]([10]))
    assert_equal(q.derivative().derivative().derivative().coefficients(), List[Int]([0]))
    assert_equal(CheckedPolynomial("x").coefficients(), List[Int]([0, 1]))
    assert_equal(CheckedPolynomial("0").coefficients(), List[Int]([0]))
    assert_equal(CheckedPolynomial("7:").coefficients(), List[Int]([7]))
    assert_equal(CheckedPolynomial("_9223372036854775808").coefficients(), List[Int]([Int.MIN]))
    assert_equal(CheckedPolynomial("9223372036854775807").coefficients(), List[Int]([Int.MAX]))
    assert_equal(CheckedPolynomial("5").derivative().coefficients(), List[Int]([0]))
    assert_equal(CheckedPolynomial("0:").derivative().coefficients(), List[Int]([0]))
    assert_equal(CheckedPolynomial("x - x").coefficients(), List[Int]([0]))
    assert_equal(CheckedPolynomial("(x * x) - (x * x)").coefficients(), List[Int]([0]))
    assert_equal(CheckedPolynomial("(x * x) - (x * x)").derivative().coefficients(), List[Int]([0]))
    assert_equal(CheckedPolynomial("0 * (x * x)").coefficients(), List[Int]([0]))
    assert_equal(CheckedPolynomial("z + 1", variable="z").coefficients(), List[Int]([1, 1]))
    assert_equal(CheckedPolynomial("3&*").coefficients(), List[Int]([0, 3]))
    assert_equal(CheckedPolynomial("*&3").coefficients(), List[Int]([0, 3]))
    assert_equal(CheckedPolynomial("4&-").coefficients(), List[Int]([4, -1]))
    assert_equal(CheckedPolynomial("-&4").coefficients(), List[Int]([-4, 1]))
    assert_equal(CheckedPolynomial("times").coefficients(), List[Int]([0, 1]))
    assert_equal(CheckedPolynomial("times reflex").coefficients(), List[Int]([0, 0, 1]))
    assert_equal(CheckedPolynomial("identity plus 1:").coefficients(), List[Int]([1, 1]))
    assert_equal(CheckedPolynomial("plus identity").coefficients(), List[Int]([0, 2]))
    assert_equal(CheckedPolynomial("minus").coefficients(), List[Int]([0, -1]))
    assert_equal(CheckedPolynomial("square atop identity").coefficients(), List[Int]([0, 0, 1]))
    assert_equal(CheckedPolynomial("square & identity").coefficients(), List[Int]([0, 0, 1]))
    assert_equal(CheckedPolynomial("3 plus square").coefficients(), List[Int]([3, 0, 1]))
    var shared = "modifier twice u is u plus u\nsquare twice"
    var ast = parse(shared)
    assert_equal(ast.nodes[ast.root].a, ast.nodes[ast.root].c)
    assert_equal(CheckedPolynomial(shared).coefficients(), List[Int]([0, 0, 2]))


def reject(source: String, message: String, position: Int) raises:
    with assert_raises(contains=message):
        _ = CheckedPolynomial(source)
    with assert_raises(contains="byte " + String(position)):
        _ = CheckedPolynomial(source)


def test_rejections() raises:
    reject("x + y", "additional variable", 4)
    reject("x&+", "free name in a verb operand", 0)
    reject("x plus square", "free name in a verb operand", 0)
    reject("(x&+) 4", "free name in a verb operand", 1)
    reject("sin x", "unsupported", 0)
    reject("identity divide 2:", "unsupported", 9)
    reject("x square x", "takes one argument", 2)
    reject("x nand x", "unsupported", 2)
    reject("sign", "unsupported", 0)
    reject("1.0 + x", "integer constant", 0)
    reject("1 2 + x", "scalar integer", 0)
    reject("9223372036854775807 + 1", "coefficient addition", 20)
    reject("_9223372036854775808 - 1", "coefficient subtraction", 21)
    reject("3037000500 * 3037000500", "coefficient multiplication", 11)
    reject("- _9223372036854775808", "coefficient subtraction", 0)
    # Products fit individually, but convolution's middle sum overflows.
    reject("(2147483648 + (2147483648 * x)) * (2147483648 + (2147483648 * x))", "convolution accumulation", 32)
    # Checked intermediate rejection is intentional even after cancellation.
    reject("(9223372036854775807 + 1) - 1", "coefficient addition", 21)
    with assert_raises(contains="derivative at byte"):
        _ = CheckedPolynomial("4611686018427387904 * (x * x)").derivative()
    assert_equal(CheckedPolynomial("4611686018427387903 * (x * x)").derivative().coefficients(), List[Int]([0, 9223372036854775806]))
    assert_equal(CheckedPolynomial("_4611686018427387904 * (x * x)").derivative().coefficients(), List[Int]([0, Int.MIN]))
    with assert_raises(contains="derivative at byte"):
        _ = CheckedPolynomial("_4611686018427387905 * (x * x)").derivative()
    with assert_raises(contains="integer Horner"):
        _ = CheckedPolynomial("x * x").evaluate_int(3037000500)
    with assert_raises(contains="degree limit"):
        _ = CheckedPolynomial("square of square of square of square of square of square")
    assert_equal(len(CheckedPolynomial("square of square of square of square of square").coefficients()), 33)
    var degree64 = CheckedPolynomial("square of square of square of square of square of square", max_degree=64)
    assert_equal(len(degree64.coefficients()), 65)
    assert_equal(degree64.evaluate_int(-1), 1)
    assert_equal(degree64.derivative().evaluate_int(-1), -64)
    with assert_raises(contains="degree limit"):
        _ = CheckedPolynomial("x * x", max_degree=1)
    with assert_raises(contains="allocation budget"):
        _ = CheckedPolynomial("x + x", coefficient_budget=5)
    assert_equal(CheckedPolynomial("x + x", coefficient_budget=6).coefficients(), List[Int]([0, 2]))
    assert_equal(CheckedPolynomial("9", max_degree=0, coefficient_budget=1).coefficients(), List[Int]([9]))
    assert_equal(CheckedPolynomial("9:", max_degree=0, coefficient_budget=1).coefficients(), List[Int]([9]))
    with assert_raises(contains="max_degree"):
        _ = CheckedPolynomial("x", max_degree=65)
    with assert_raises(contains="coefficient_budget"):
        _ = CheckedPolynomial("x", coefficient_budget=0)
    with assert_raises(contains="variable must"):
        _ = CheckedPolynomial("x", variable="sin")
    with assert_raises(contains="syntax at byte"):
        _ = CheckedPolynomial("x + (")


def test_preserved_source() raises:
    var before = jj.Expr["sin"].describe()
    var value = jj.Expr["sin"].apply(0.5)
    with assert_raises(contains="'sin'"):
        _ = CheckedPolynomial("sin")
    assert_equal(jj.Expr["sin"].describe(), before)
    assert_equal(jj.Expr["sin"].apply(0.5), value)
    var env = Session()
    env.assign("x", jj.Noun(3))
    env.assign("y", jj.Noun(5))
    with assert_raises(contains="literal operand"):
        _ = assign_phrase["x&+"](env, "shift")
    reject("x&+", "free name in a verb operand", 0)
    assert_equal(evaluate["x + y"](env).as_int(), 8)
    reject("x + y", "'y'", 4)
    assert_equal(evaluate["x + y"](env).as_int(), 8)
    var description = jj.Expr[DIFFERENCE].describe()
    _ = CheckedPolynomial(DIFFERENCE)
    assert_equal(jj.Expr[DIFFERENCE].describe(), description)


def test_rounding_contracts() raises:
    var x = Float64(9007199254740992)
    var p = CheckedPolynomial(DIFFERENCE)
    assert_equal(jj.Expr[DIFFERENCE].apply(x), 0.0)
    assert_equal(p.evaluate(x), Float64(18014398509481984))
    assert_equal(p.evaluate_int(9007199254740992), 18014398509481985)
    # The product rounds to 2^53 before subtraction. Fusing the two
    # operations would instead preserve the residual 1 - 2^-52.
    var linear = CheckedPolynomial("(9007199254740991 * x) - 9007199254740992")
    var next_one = Float64(1) + Float64(1) / Float64(4503599627370496)
    assert_equal(linear.evaluate(next_one), 0.0)
    var near = Float64(1) + Float64(1) / 1024
    var expanded = CheckedPolynomial(NEAR_ROOT)
    # Independent binomial coefficients establish that the numerical error
    # belongs to evaluation of the correct expanded polynomial.
    assert_equal(expanded.coefficients(), List[Int]([
        1, -20, 190, -1140, 4845, -15504, 38760, -77520,
        125970, -167960, 184756, -167960, 125970, -77520,
        38760, -15504, 4845, -1140, 190, -20, 1,
    ]))
    var exact = pow(Float64(2), Float64(-200))
    var factored = jj.Expr[NEAR_ROOT].apply(near)
    var horner = expanded.evaluate(near)
    assert_equal(factored, exact)
    assert_true(abs(horner - exact) > exact)
    print("rounding,difference,source=", jj.Expr[DIFFERENCE].apply(x), ",horner=", p.evaluate(x), ",exact=18014398509481985", sep="")
    print("rounding,near-root,factored=", factored, ",horner=", horner, ",exact=", exact, sep="")


def main() raises:
    test_canonical_and_reuse()
    test_rejections()
    test_preserved_source()
    test_rounding_contracts()
    print("PASS checked polynomial trial")
