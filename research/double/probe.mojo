"""Exercise the patched extractor, ordinary evaluation and existing regression tests."""
import mojj as jj
from mojj.polynomial import CheckedPolynomial
from std.testing import assert_equal, assert_raises
from test_polynomial import main as regression, reject
from demo import Context, Choices, formula
from deferred import Fraction, q, expect


def main() raises:
    regression()
    var p = CheckedPolynomial("double", coefficient_budget=4)
    assert_equal(p.source(), "double")
    assert_equal(p.coefficients(), List[Int]([0, 2]))
    assert_equal(jj.Expr["double"].describe(), "double")
    for alias in ["plus reflex", "+:", "identity plus identity", "double x"]:
        assert_equal(CheckedPolynomial(alias).coefficients(), p.coefficients())
    for source in ["double of square", "(plus reflex) of square", "double (x * x)"]:
        assert_equal(CheckedPolynomial(source).coefficients(), List[Int]([0, 0, 2]))
    assert_equal(CheckedPolynomial("square of double").coefficients(), List[Int]([0, 0, 4]))
    assert_equal(CheckedPolynomial("double (x - x)").coefficients(), List[Int]([0]))
    assert_equal(p.derivative().coefficients(), List[Int]([2]))
    assert_equal(jj.Expr["double derivative"].apply(7.0), 2.0)
    reject("double derivative", "unsupported", 7)
    reject("nor", "takes two arguments", 0)
    reject("x double x", "takes one argument", 2)
    reject("x +: x", "unsupported", 2)
    reject("x nor x", "unsupported", 2)
    reject("identity nor identity", "unsupported", 9)
    assert_equal(jj.Expr["+:"].dyad(jj.Noun(False), jj.Noun(False)).as_bool(), True)
    assert_equal(jj.Expr["double"].monad(jj.Noun(True)).as_int(), 2)
    with assert_raises(contains="allocation budget"):
        _ = CheckedPolynomial("double", coefficient_budget=3)
    assert_equal(CheckedPolynomial("plus reflex", coefficient_budget=4).coefficients(), p.coefficients())
    with assert_raises(contains="allocation budget"):
        _ = CheckedPolynomial("identity plus identity", coefficient_budget=4)
    print("PASS monad, composition, alias costs, dyadic isolation and derivative boundary")

    var env = Context(1, 0)
    var velocity = env.extract("double")
    var positions = env.integrate(velocity)
    var choices = Choices(env.scope, Dict[Int, Fraction]())
    var selected = choices.through(positions, q(3), [q(11)])
    assert_equal(formula(positions, selected), "x^2 + 2")
    expect(selected.member(positions)(q(5)), 27)
    print("PASS double through (3, 11) gives x^2 + 2 and p(5) = 27")

    var lo = Int.MIN // 2
    var hi = Int.MAX // 2
    for x in [lo, -7, 0, 1, hi]:
        assert_equal(p.evaluate_int(x), jj.Expr["double"].monad(jj.Noun(x)).as_int())
        assert_equal(p.evaluate_int(x), jj.Expr["plus reflex"].monad(jj.Noun(x)).as_int())
    for x in [lo - 1, hi + 1]:
        with assert_raises(contains="integer Horner"):
            _ = p.evaluate_int(x)
        with assert_raises(contains="overflow"):
            _ = jj.Expr["double"].monad(jj.Noun(x))
    assert_equal(CheckedPolynomial("double _4611686018427387904").evaluate_int(0), Int.MIN)
    assert_equal(CheckedPolynomial("double 4611686018427387903").evaluate_int(0), Int.MAX - 1)
    reject("double _4611686018427387905", "coefficient addition", 0)
    reject("1 + double 4611686018427387904", "coefficient addition", 4)
    reject("double 1.0", "integer constant", 7)
    print("PASS signed boundaries, coefficient errors and Boolean promotion")

    comptime source = "double of ((square of (identity plus 1:)) minus square)"
    var q = CheckedPolynomial(source)
    var large = 9007199254740992
    assert_equal(q.coefficients(), List[Int]([2, 4]))
    assert_equal(jj.Expr[source].apply(Float64(large)), 0.0)
    assert_equal(q.evaluate(Float64(large)), Float64(36028797018963968))
    assert_equal(q.evaluate_int(large), 36028797018963970)
    print("PASS at 2^53: source 0, Float64 Horner 36028797018963968, exact 36028797018963970")
