"""Bounded display experiment. The driver supplies Moxi's pinned model in a temporary directory."""
from std.testing import assert_equal, assert_true
from mojj._syntax import Kind, NumberKind, Part, Syntax, parse
from mojj.polynomial import CheckedPolynomial
from model import MathKind, parse_math


@fieldwise_init
struct Reading(ImplicitlyCopyable):
    var ascii: String
    var notation: String


def read_verb(tree: Syntax, index: Int, x: Reading) raises -> Reading:
    var n = tree.nodes[index]
    if n.kind == Kind.RIGHT:
        return x.copy()
    if n.kind == Kind.SQUARE:
        if x.ascii.endswith("^2"):
            return Reading(
                "(" + x.ascii + ")^2",
                'scripts(group("(", ")", ' + x.notation + "), ?, 2, ?, ?)",
            )
        return Reading(x.ascii + "^2", "scripts(" + x.notation + ", ?, 2, ?, ?)")
    if n.kind == Kind.COMPOSE:
        return read_verb(tree, n.a, read_verb(tree, n.b, x))
    if n.kind == Kind.BIND_RIGHT and tree.nodes[n.a].kind == Kind.PLUS:
        var number = tree.nodes[n.b]
        if number.kind == Kind.LITERAL and number.b == 1:
            var value = tree.numbers[number.a]
            if value.kind != NumberKind.REAL and value.integer >= 0:
                var digit = String(value.integer)
                return Reading(
                    "(" + x.ascii + " + " + digit + ")",
                    'group("(", ")", row(' + x.notation + ", +, " + digit + "))",
                )
    if n.kind == Kind.FORK and tree.nodes[n.b].kind == Kind.MINUS:
        var left = read_verb(tree, n.a, x)
        var right = read_verb(tree, n.c, x)
        return Reading(
            "(" + left.ascii + " - " + right.ascii + ")",
            'group("(", ")", row(' + left.notation + ", -, " + right.notation + "))",
        )
    raise Error("unsupported display at byte " + String(n.position))


def round_trip(source: String) raises:
    var doc = parse_math(source)
    assert_true(doc.nodes[doc.root].kind != MathKind.ERROR)
    assert_equal(doc.text(), source)
    print(source)


def main() raises:
    var phrase = String("(square of (plus bind 1)) minus square")
    var tree = parse(phrase, True)
    assert_equal(tree.error, String(""))
    assert_true(tree.part == Part.VERB)
    var reading = read_verb(tree, tree.root, Reading("x", "x"))
    assert_equal(reading.ascii, String("((x + 1)^2 - x^2)"))
    print(reading.ascii)
    round_trip(reading.notation)
    var nested = parse("square of square", True)
    assert_equal(nested.error, String(""))
    var power = read_verb(nested, nested.root, Reading("x", "x"))
    assert_equal(power.ascii, String("(x^2)^2"))
    round_trip(power.notation)
    var polynomial = CheckedPolynomial(phrase)
    assert_equal(polynomial.coefficients(), List[Int]([1, 2]))
    print(polynomial.coefficients())
    round_trip("row(frac(scripts(x, ?, 2, ?, ?), 2), +, C)")
    round_trip("integral(x, 0, 1, x)")
    var unbounded = String("integral(x, ?, ?, x)")
    round_trip(unbounded)
    var doc = parse_math(unbounded)
    assert_true(doc.slot_exists(doc.root, 1) and doc.slot_exists(doc.root, 2))
    print("lower and upper slots present:", doc.slot_exists(doc.root, 1), doc.slot_exists(doc.root, 2))
    var invalid = parse_math("integral(x, x)")
    assert_true(invalid.nodes[invalid.root].kind == MathKind.ERROR)
    var derivative = parse("square derivative", True)
    assert_equal(derivative.error, String(""))
    var root = derivative.nodes[derivative.root]
    assert_true(root.kind == Kind.DERIVATIVE)
    assert_true(derivative.nodes[root.a].kind == Kind.BIND_LEFT)
    print("square derivative: child is a left bond")
