"""Analytic references and boundary checks for composable scalar derivatives."""
import mojj as jj
from mojj._syntax import Kind, parse
from std.math import cos, sin, tanh
from std.testing import assert_equal, assert_true, assert_raises


def close(actual: Float64, expected: Float64) raises:
    assert_true(abs(actual - expected) <= 2e-13 * max(1.0, abs(expected)))


def test_analytic() raises:
    for x in [-2.0, -0.5, 0.0, 0.25, 1.5, 2.0]:
        close(jj.Expr["times derivative"].apply(x), 1.0)
        close(jj.Expr["identity derivative"].apply(x), 1.0)
        close(jj.Expr["increment derivative"].apply(x), 1.0)
        close(jj.Expr["decrement derivative"].apply(x), 1.0)
        close(jj.Expr["(square of increment) derivative"].apply(x), 2.0 * (x + 1.0))
        close(jj.Expr["(square of decrement) derivative"].apply(x), 2.0 * (x - 1.0))
        close(jj.Expr["4.25: derivative"].apply(x), 0.0)
        close(jj.Expr["square derivative"].apply(x), 2.0 * x)
        close(jj.Expr["sin derivative"].apply(x), cos(x))
        close(jj.Expr["cos derivative"].apply(x), -sin(x))
        close(jj.Expr["(7&o.) derivative"].apply(x), 1.0 - tanh(x) * tanh(x))
        close(jj.Expr["numpy.tanh derivative"].apply(x), 1.0 - tanh(x) * tanh(x))
        close(jj.Expr["(square plus sin) derivative"].apply(x), 2.0 * x + cos(x))
        close(jj.Expr["(square times sin) derivative"].apply(x), 2.0 * x * sin(x) + x * x * cos(x))
        close(jj.Expr["(square of sin) derivative"].apply(x), 2.0 * sin(x) * cos(x))
        close(jj.Expr["(square atop sin) derivative"].apply(x), 2.0 * sin(x) * cos(x))
        close(jj.Expr["(square & sin) derivative"].apply(x), 2.0 * sin(x) * cos(x))
        close(jj.Expr["square derivative of sin"].apply(x), 2.0 * sin(x))
        close(jj.Expr["square of sin derivative"].apply(x), cos(x) * cos(x))
        close(jj.Expr["square of (sin derivative)"].apply(x), cos(x) * cos(x))
        close(jj.Expr["square derivative derivative"].apply(x), 2.0)
        close(jj.Expr["(3&*) derivative"].apply(x), 3.0)
        close(jj.Expr["(*&4.5) derivative"].apply(x), 4.5)
        close(jj.Expr["(5&-) derivative"].apply(x), -1.0)
        close(jj.Expr["(-&5) derivative"].apply(x), 1.0)
        close(jj.Expr["(times reflex) derivative"].apply(x), 2.0 * x)
        close(jj.Expr["modifier slope u is u derivative\nsquare slope"].apply(x), 2.0 * x)


def test_structure_and_boundaries() raises:
    assert_equal(jj.Expr["square"].describe(), "square")
    assert_equal(jj.Expr["square derivative"].describe(), "scalar_derivative(2&*)")
    var tree = parse("(square of sin) derivative")
    assert_equal(tree.error, "")
    assert_true(tree.nodes[tree.root].kind == Kind.DERIVATIVE)
    assert_true(tree.nodes[tree.nodes[tree.root].a].kind == Kind.FORK)
    var shared = parse("modifier twice u is u plus u\n(square twice) derivative")
    assert_equal(shared.error, "")
    var branch = shared.nodes[shared.nodes[shared.root].a]
    assert_equal(branch.a, branch.c)
    with assert_raises(contains="requires a scalar"):
        _ = jj.Expr["square derivative"].monad(jj.jj([1.0, 2.0]))
    with assert_raises(contains="monadic scalar"):
        _ = jj.Expr["square derivative"].dyad(jj.jj(1.0), jj.jj(2.0))
    close(jj.Expr["square derivative 3.0"].value().as_float(), 6.0)
    for source in ["floor derivative", "(square divide sin) derivative", "sum derivative", "numpy.exp derivative", "(3&o.) derivative"]:
        var unsupported = parse(source)
        assert_true(unsupported.error.find("derivative does not support") >= 0)
    # Native author-supplied slope pairs do not register a parser rule.
    var wrapped = parse("(numpy.log1p of square) derivative")
    assert_equal(
        wrapped.error,
        "Mojj syntax at byte 1: derivative does not support 'numpy.log1p' in this scalar role",
    )
    var noun = parse("3 derivative")
    assert_true(noun.error.find("requires a verb operand") >= 0)
    var bounded = parse("(square of square of square of square) derivative derivative derivative")
    assert_true(bounded.error != "")


def main() raises:
    test_analytic()
    test_structure_and_boundaries()
    print("PASS test_scalar_derivative")
