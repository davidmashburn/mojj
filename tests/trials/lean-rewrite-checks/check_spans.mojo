"""Check final reachable recipe coverage against an unbounded stage oracle."""

from std.collections import List
from std.testing import assert_equal, assert_true
from mojj._syntax import Kind, Syntax, parse
from mojj._recipes import _Patterns, _edge, _MAX_RECIPE_STAGES, _recipe_index, _recipe_span
from mojj._optimizer import _group_recipe, _lower, _RECIPE_NODE_FACTOR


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


def exact_subtree(
    ast: Syntax, root: Int, target: List[Int], call: Kind,
) -> Tuple[Int, Kind]:
    # Search only reachable nodes, independently of _edge and _recipe_span.
    # Stage IDs distinguish repeated spellings and identify this occurrence.
    var full = List[Int]()
    leaves(ast, root, full)
    if full == target:
        return (root, call)
    var node = ast.nodes[root]
    if node.kind == Kind.COMPOSE:
        var found, actual_call = exact_subtree(ast, node.a, target, Kind.MONAD)
        if found:
            return (found, actual_call)
        return exact_subtree(ast, node.b, target, call)
    return (0, call)


def right_boundary(ast: Syntax, root: Int, target: List[Int]) -> Bool:
    # A dyadic span can be exposed only when it is the suffix of some
    # original subtree. This full-tree oracle does not use mutable windows.
    var full = List[Int]()
    leaves(ast, root, full)
    if len(full) >= len(target):
        var suffix = True
        for k in range(len(target)):
            if full[len(full) - len(target) + k] != target[k]:
                suffix = False
                break
        if suffix:
            return True
    var node = ast.nodes[root]
    if node.kind == Kind.COMPOSE:
        return right_boundary(ast, node.a, target) or right_boundary(ast, node.b, target)
    return False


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


def regroup(
    mut ast: Syntax, original: List[Int], target: List[Int], call: Kind, recipe: Int,
) raises -> Int:
    var patterns = _Patterns()
    var hits = 0
    # Match the optimizer's child-before-parent traversal. Newly allocated
    # composition nodes are never revisited by this pass.
    var original_nodes = len(ast.nodes)
    for i in range(original_nodes):
        var node = ast.nodes[i]
        if node.kind != Kind.COMPOSE:
            continue
        var outer = List[Int]()
        var inner = List[Int]()
        _edge(ast, node.a, True, outer)
        _edge(ast, node.b, False, inner)
        assert_true(len(outer) <= _MAX_RECIPE_STAGES)
        assert_true(len(inner) <= _MAX_RECIPE_STAGES)
        var left, right = _recipe_span(ast, outer, inner, patterns)
        if left:
            assert_true(right > 0)
            var before = check_edge(ast, node.a, True, left, outer)
            var after = check_edge(ast, node.b, False, right, inner)
            assert_true(before or after)
            assert_true(call != Kind.DYAD or not after)
            assert_equal(left + right, len(target))
            _ = _group_recipe(ast, i, patterns, _RECIPE_NODE_FACTOR * original_nodes)
            var rebuilt = ast.nodes[i]
            var phrase = rebuilt.b if before else rebuilt.a
            if before and after:
                phrase = ast.nodes[phrase].a
            var matched = List[Int]()
            leaves(ast, phrase, matched)
            assert_equal(matched, target)
            assert_equal(_recipe_index(ast, phrase, call), recipe)
            hits += 1
        else:
            _ = _group_recipe(ast, i, patterns, _RECIPE_NODE_FACTOR * original_nodes)
    var rebuilt = List[Int]()
    leaves(ast, ast.root, rebuilt)
    # The exact sequence of source stage IDs rules out lost, duplicated,
    # replaced, or reordered stages, including equal-spelling occurrences.
    assert_equal(original, rebuilt)
    return hits


def check_sources(
    label: String, sources: List[String], words: List[String], start: Int, size: Int,
    call: Kind, recipe: Int, expected_eligible: Int,
) raises:
    var initial = 0
    var covered = 0
    var eligible = 0
    var executable = 0
    var hits = 0
    var can_execute = call == Kind.MONAD or start + size == len(words)
    for source in sources:
        var ast = parse(source.copy())
        assert_equal(ast.error, "", source)
        var original = List[Int]()
        leaves(ast, ast.root, original)
        assert_equal(len(original), len(words))
        var target = List[Int]()
        for k in range(size):
            target.append(original[start + k])
        var allowed = call != Kind.DYAD or right_boundary(ast, ast.root, target)
        if allowed:
            eligible += 1
        var old_occurrence, _ = exact_subtree(ast, ast.root, target, call)
        if old_occurrence:
            initial += 1
        hits += regroup(ast, original, target, call, recipe)
        var occurrence, actual_call = exact_subtree(ast, ast.root, target, call)
        assert_true(not old_occurrence or occurrence != 0, source)
        if occurrence:
            assert_true(allowed, source)
            covered += 1
            assert_equal(_recipe_index(ast, occurrence, call), recipe, source)
            var other_call = Kind.DYAD if call == Kind.MONAD else Kind.MONAD
            assert_equal(_recipe_index(ast, occurrence, other_call), -1, source)
            assert_equal(actual_call == call, can_execute, source)
            if actual_call == call:
                executable += 1
            assert_equal(
                _recipe_index(ast, occurrence, actual_call),
                recipe if can_execute else -1, source,
            )
    assert_equal(eligible, expected_eligible)
    assert_true(initial < eligible)
    print(label, ":", len(sources), "trees,", initial, "initial exact,",
          covered, "final exact /", eligible, "eligible,", executable,
          "executable,", hits, "partial matches")
    assert_equal(covered, eligible, label)
    assert_equal(executable, eligible if can_execute else 0, label)


def sweep(
    label: String, words: List[String], start: Int, size: Int, call: Kind,
    recipe: Int, expected_eligible: Int,
) raises:
    var trees = forms(words, 0, len(words))
    assert_equal(len(trees), 429)
    check_sources(label, trees, words, start, size, call, recipe, expected_eligible)


def skew(words: List[String], start: Int, end: Int, rightward: Bool) -> String:
    if end == start + 1:
        return words[start].copy()
    if rightward:
        return "(" + words[start] + " of " + skew(words, start + 1, end, rightward) + ")"
    return "(" + skew(words, start, end - 1, rightward) + " of " + words[end - 1] + ")"


def check_limit() raises:
    # This join needs two new nodes. A one-node allowance must leave both
    # edges intact and discard the entire speculative suffix.
    var ast = parse("(double of numpy.sqrt) of (numpy.var of reverse)")
    assert_equal(ast.error, "")
    var original = len(ast.nodes)
    var root = ast.root
    var join = ast.nodes[root]
    var patterns = _Patterns()
    for allowance in range(2):
        _ = _group_recipe(ast, root, patterns, original + allowance)
        assert_equal(len(ast.nodes), original)
        assert_equal(ast.nodes[root].a, join.a)
        assert_equal(ast.nodes[root].b, join.b)
    _ = _group_recipe(ast, root, patterns, original + 2)
    assert_equal(len(ast.nodes), original + 2)
    assert_equal(_recipe_index(ast, ast.nodes[ast.nodes[root].b].a), 4)


def check_shared(words: String, crossing: Bool) raises:
    # Each twice doubles the expanded expression. Compare the lowering pass
    # with visiting every join, including those skipped after a repeated miss.
    var source = "modifier twice f is f of f\n(" + words + ")"
    for _ in range(15):
        source += " twice"
    var ast = parse(source.copy())
    assert_equal(ast.error, "")
    var original = len(ast.nodes)
    var expected = List[Int]()
    leaves(ast, ast.root, expected)
    var lowered = _lower(ast^)
    assert_equal(len(lowered.nodes) > original, crossing)
    assert_true(len(lowered.nodes) <= 4 * original)
    var actual = List[Int]()
    leaves(lowered, lowered.root, actual)
    assert_equal(actual, expected)

    var uncached = parse(source^)
    var patterns = _Patterns()
    for i in range(original):
        if uncached.nodes[i].kind == Kind.COMPOSE:
            _ = _group_recipe(uncached, i, patterns, _RECIPE_NODE_FACTOR * original)
    assert_equal(len(lowered.nodes), len(uncached.nodes))
    for i in range(len(lowered.nodes)):
        assert_equal(lowered.nodes[i].a, uncached.nodes[i].a)
        assert_equal(lowered.nodes[i].b, uncached.nodes[i].b)


def main() raises:
    check_limit()
    check_shared("numpy.tanh of numpy.tanh", False)
    check_shared("numpy.sqrt of numpy.std", False)
    check_shared("numpy.sqrt of numpy.var", False)
    check_shared("numpy.var of numpy.sqrt", True)
    sweep("head", ["reverse", "double", "(0 bind gather)", "(1 bind take)",
           "square", "reverse", "increment", "halve"], 2, 2, Kind.MONAD, 26, 429)
    sweep("tail", ["reverse", "double", "(0 bind gather)", "(_1 bind take)",
           "square", "reverse", "increment", "halve"], 2, 2, Kind.MONAD, 27, 429)
    sweep("std", ["reverse", "double", "numpy.sqrt", "numpy.var",
           "square", "reverse", "increment", "halve"], 2, 2, Kind.MONAD, 4, 429)
    sweep("expit", ["double", "reverse", "numpy.reciprocal", "increment",
           "numpy.exp", "numpy.negative", "square", "reverse"], 2, 4, Kind.MONAD, 3, 429)
    sweep("search at end", ["reverse", "double", "increment", "square", "reverse",
           "(plus insert)", "(plus bind 0)", "(less insert)"], 5, 3, Kind.DYAD, 11, 429)
    # There are 199 original trees with a subtree ending at this span's
    # right boundary. Exposing it there is structural only: the remaining
    # inner stages mean the span itself is called monadically.
    sweep("search in middle", ["reverse", "double", "increment", "(plus insert)", "(plus bind 0)",
           "(less insert)", "square", "reverse"], 3, 3, Kind.DYAD, 11, 199)

    # Both target stages are hidden more than four composition edges from
    # the join. Build this shape independently of the exhaustive generator.
    var words = List[String](["reverse", "double", "increment", "square", "halve", "numpy.sqrt",
                             "numpy.var", "reverse", "double", "increment", "square", "halve"])
    var source = "(" + skew(words, 0, 6, True) + " of " + skew(words, 6, len(words), False) + ")"
    check_sources("deep/skew", [source^], words, 5, 2, Kind.MONAD, 4, 1)
