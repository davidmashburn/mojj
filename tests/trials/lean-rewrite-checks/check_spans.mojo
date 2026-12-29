"""Exercise the mutable recipe window and rebuild against a flat stage oracle."""

from std.collections import List
from std.testing import assert_equal, assert_true
from mojj._syntax import Kind, Syntax, parse
from mojj._recipes import _Patterns, _edge, _MAX_RECIPE_STAGES, _recipe_span
from mojj._optimizer import _group_recipe


def forms(words: List[String], start: Int, end: Int) -> List[String]:
    if end == start + 1:
        return [words[start].copy()]
    var result = List[String]()
    for split in range(start + 1, end):
        for left in forms(words, start, split):
            for right in forms(words, split, end):
                result.append("(" + left + " of " + right + ")")
    return result^


def leaves(ast: Syntax, root: Int, mut dest: List[Int]):
    var node = ast.nodes[root]
    if node.kind == Kind.COMPOSE:
        leaves(ast, node.a, dest)
        leaves(ast, node.b, dest)
    else:
        dest.append(root)


def check_edge(ast: Syntax, root: Int, outer: Bool, count: Int, edge: List[Int]) raises -> Bool:
    var full = List[Int]()
    leaves(ast, root, full)
    assert_true(count <= len(edge) and len(edge) <= _MAX_RECIPE_STAGES)
    for i in range(count):
        assert_equal(edge[i], full[len(full) - 1 - i if outer else i])
    # Each side of a successful span is shorter than the window capacity.
    # Even an opaque next chunk must signal that something remains.
    assert_equal(count == len(edge), count == len(full))
    return count < len(full)


def sweep(words: List[String], start: Int, size: Int, dyadic: Bool) raises:
    var trees = forms(words, 0, len(words))
    var hits = 0
    var opaque = 0
    for source in trees:
        var ast = parse(source.copy())
        assert_equal(ast.error, "")
        var original = List[Int]()
        leaves(ast, ast.root, original)
        assert_equal(len(original), len(words))
        var patterns = _Patterns()
        # Match the optimizer's child-before-parent traversal. Only original
        # nodes are visited, even when grouping allocates new nodes.
        for i in range(len(ast.nodes)):
            var node = ast.nodes[i]
            if node.kind != Kind.COMPOSE:
                continue
            var outer = List[Int]()
            var inner = List[Int]()
            _edge(ast, node.a, True, outer)
            _edge(ast, node.b, False, inner)
            for chunk in outer:
                if ast.nodes[chunk].kind == Kind.COMPOSE:
                    opaque += 1
            for chunk in inner:
                if ast.nodes[chunk].kind == Kind.COMPOSE:
                    opaque += 1
            var left, right = _recipe_span(ast, outer, inner, patterns)
            if left:
                assert_true(right > 0)
                var before = check_edge(ast, node.a, True, left, outer)
                var after = check_edge(ast, node.b, False, right, inner)
                assert_true(before or after)
                assert_true(not dyadic or not after)
                assert_equal(left + right, size)
                _group_recipe(ast, i, patterns)
                var rebuilt = ast.nodes[i]
                var phrase = rebuilt.b if before else rebuilt.a
                if before and after:
                    phrase = ast.nodes[phrase].a
                var matched = List[Int]()
                leaves(ast, phrase, matched)
                assert_equal(len(matched), size)
                for k in range(size):
                    assert_equal(matched[k], original[start + k])
                hits += 1
            else:
                _group_recipe(ast, i, patterns)
        var rebuilt = List[Int]()
        leaves(ast, ast.root, rebuilt)
        assert_equal(original, rebuilt)
    assert_equal(len(trees), 429)
    assert_true(hits > 0 and opaque > 0)
    print(len(trees), "trees,", hits, "partial matches,", opaque, "opaque chunks")


def main() raises:
    sweep(["reverse", "double", "(0 bind gather)", "(1 bind take)",
           "square", "reverse", "increment", "halve"], 2, 2, False)
    sweep(["reverse", "double", "(0 bind gather)", "(_1 bind take)",
           "square", "reverse", "increment", "halve"], 2, 2, False)
    sweep(["reverse", "double", "numpy.sqrt", "numpy.var",
           "square", "reverse", "increment", "halve"], 2, 2, False)
    sweep(["double", "reverse", "numpy.reciprocal", "increment",
           "numpy.exp", "numpy.negative", "square", "reverse"], 2, 4, False)
    sweep(["reverse", "double", "increment", "square", "reverse",
           "(plus insert)", "(plus bind 0)", "(less insert)"], 5, 3, True)
    sweep(["reverse", "double", "increment", "(plus insert)", "(plus bind 0)",
           "(less insert)", "square", "reverse"], 3, 3, True)
