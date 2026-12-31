"""Export numeric parser records for a bounded set of integer-only fixtures."""
import mojj as jj
from std.math import cos, sin
from std.sys import argv
from std.testing import assert_equal, assert_raises, assert_true
from mojj._syntax import GroupKind, Kind, NumberKind, Part, parse
from model import MathKind, parse_math


def witnesses() raises:
    var x = Float64(0.5)
    var chain = jj.Expr["(square of sin) derivative"].apply(x)
    var outer = jj.Expr["square derivative of sin"].apply(x)
    var inner = jj.Expr["square of sin derivative"].apply(x)
    assert_true(abs(chain - 2 * sin(x) * cos(x)) < 1e-12)
    assert_true(abs(outer - 2 * sin(x)) < 1e-12)
    assert_true(abs(inner - cos(x) * cos(x)) < 1e-12)
    print("chain, outer, inner at 0.5", chain, outer, inner)
    assert_equal(jj.Expr["2:"].apply(x), Float64(2))
    assert_equal(jj.Expr["2: of identity"].apply(x), Float64(2))
    assert_equal(jj.Expr["2: derivative"].apply(x), Float64(0))
    assert_equal(jj.Expr["2: of square derivative"].apply(x), Float64(2))
    with assert_raises(contains="Int overflow in square"):
        _ = jj.Expr["2: of (square of 3037000500:)"].apply(x)
    with assert_raises(contains="circle trigonometric argument exceeds"):
        _ = jj.Expr["2: of (sin of 600000000:)"].apply(x)
    assert_true(abs(jj.Expr["(1 plus 0) bind circle"].apply(x) - sin(x)) < 1e-12)
    print("constant applications checked, including integer overflow and circle range")
    var v = jj.jj([2.0, 3.0, 4.0])
    var flat = jj.Expr["identity append square"].monad(v)
    var cols = jj.Expr["identity stitch square"].monad(v)
    var rows = jj.Expr["identity laminate square"].monad(v)
    assert_equal(flat.dims(), List[Int]([6]))
    assert_equal(cols.dims(), List[Int]([3, 2]))
    assert_equal(rows.dims(), List[Int]([2, 3]))
    assert_equal(flat.as_floats(), List[Float64]([2.0, 3.0, 4.0, 4.0, 9.0, 16.0]))
    assert_equal(rows.as_floats(), flat.as_floats())
    assert_equal(cols.as_floats(), List[Float64]([2.0, 4.0, 3.0, 9.0, 4.0, 16.0]))
    print("append, stitch, laminate shapes", flat.dims(), cols.dims(), rows.dims())


def main() raises:
    var args = argv()
    if len(args) == 1:
        witnesses()
    for i in range(1, len(args)):
        if args[i].startswith("moxi:"):
            var source = String(args[i][byte=5:])
            var doc = parse_math(source)
            for node in doc.nodes:
                assert_true(node.kind != MathKind.ERROR)
            assert_equal(doc.text(), source)
            print("ok")
            continue
        print("case", i)
        var tree = parse(args[i], session=False, trace=True)
        if tree.error != "":
            print("error", tree.error)
            continue
        if tree.part != Part.VERB or tree.nodes[tree.root].bad_monad:
            print("error expected a verb callable with one argument")
            continue
        print("root", tree.root)
        var plain = parse(args[i])
        assert_equal(plain.error, tree.error)
        assert_equal(plain.root, tree.root)
        assert_equal(len(plain.nodes), len(tree.nodes))
        assert_equal(len(plain.numbers), len(tree.numbers))
        for j in range(1, len(tree.nodes)):
            var n = tree.nodes[j]
            var p = plain.nodes[j]
            assert_true(n.kind == p.kind and n.position == p.position and n.role == p.role)
            assert_true(n.a == p.a and n.b == p.b and n.c == p.c)
            var value = 0
            if n.kind == Kind.LITERAL:
                if n.b != 1 or tree.numbers[n.a].kind == NumberKind.REAL:
                    print("error display requires scalar integer literals at byte", n.position)
                    break
                assert_equal(tree.numbers[n.a].integer, plain.numbers[p.a].integer)
                value = Int(tree.numbers[n.a].integer)
            print("node", j, n.kind.code, n.position, n.role.code, n.a, n.b, n.c, value)
        for group in tree.groups:
            if group.kind == GroupKind.DERIVED_VERB:
                print("group", group.start, group.end)
        for term in tree.tokens:
            if term.kind == Kind.DERIVATIVE:
                print("token", term.position, term.end)
