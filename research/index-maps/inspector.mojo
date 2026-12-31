"""Numeric records for the two symbolic array probes."""
from mojj._syntax import Kind, Part, parse
from std.testing import assert_equal, assert_true


def inspect(source: String) raises:
    var tree = parse(source, session=True)
    assert_equal(tree.error, String(""))
    assert_true(tree.part == Part.NOUN)
    print("root", tree.root)
    for j in range(1, len(tree.nodes)):
        var n = tree.nodes[j]
        var word = tree.name_at(n.position)
        if n.kind == Kind.LITERAL:
            assert_equal(n.b, 1)
            word = String(tree.numbers[n.a].integer)
        print("node", j, n.kind.code, n.a, n.b, n.c, word)
