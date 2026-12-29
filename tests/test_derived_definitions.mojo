"""Keep inspectable built-in phrases equal to their parser expansions."""
from std.memory import bitcast
from std.testing import assert_equal, assert_true
from mojj._syntax import (
    Kind, Part, Syntax, _DERIVED_DEFINITIONS, derived_definition, parse,
)


def _position(position: Int, start: Int, length: Int) -> Int:
    # Nodes inside an expansion all belong to the one public word. Positions
    # following it move only by the difference in written byte lengths.
    if position < start:
        return position
    if position < start + length:
        return start
    return position - length + 1


def _node(
    syntax: Syntax, index: Int, start: Int, length: Int,
    include_errors: Bool = True,
) -> String:
    if index == 0:
        return "-"
    var node = syntax.nodes[index]
    var key = String(node.kind.code) + ":" + String(node.role.code)
    key += ":" + String(node.depth) + ":" + String(_position(node.position, start, length))
    if include_errors:
        # A bad-call target can point at itself. Compare that target's shape
        # without traversing its own error summaries or raw storage index.
        key += "[" + _node(syntax, node.bad_monad, start, length, False)
        key += "," + _node(syntax, node.bad_dyad, start, length, False) + "]"
    if node.kind == Kind.LITERAL:
        key += "=" + String(node.b) + ":" + String(node.c)
        for i in range(node.a, node.a + node.b):
            var number = syntax.numbers[i]
            key += "(" + String(number.kind.code) + "," + String(number.integer)
            key += "," + String(bitcast[DType.uint64](number.real)) + ")"
    else:
        key += "(" + _node(syntax, node.a, start, length, include_errors)
        key += "," + _node(syntax, node.b, start, length, include_errors)
        key += "," + _node(syntax, node.c, start, length, include_errors) + ")"
    return key


def _check(word: String, phrase: String, prefix: String = "", suffix: String = "") raises:
    var actual = parse(prefix + word + suffix, session=True, trace=True)
    var expanded = "(" + phrase + ")"
    var expected = parse(prefix + expanded + suffix, session=True, trace=True)
    assert_equal(actual.error, "")
    assert_equal(expected.error, "")
    assert_equal(actual.part.code, expected.part.code)
    assert_equal(len(actual.nodes), len(expected.nodes))
    assert_equal(len(actual.numbers), len(expected.numbers))
    var start = prefix.byte_length()
    assert_equal(
        _node(actual, actual.root, start, word.byte_length()),
        _node(expected, expected.root, start, expanded.byte_length()),
    )
    # Compare every stored node too, including any not reachable from root.
    # Construction order and literal offsets are deliberately not a contract.
    for i in range(1, len(actual.nodes)):
        var key = _node(actual, i, start, word.byte_length())
        var actual_count = 0
        var expected_count = 0
        for j in range(1, len(actual.nodes)):
            if key == _node(actual, j, start, word.byte_length()):
                actual_count += 1
        for j in range(1, len(expected.nodes)):
            if key == _node(expected, j, start, expanded.byte_length()):
                expected_count += 1
        assert_equal(actual_count, expected_count)


def _balanced(word: String, leaves: Int) -> String:
    if leaves == 1:
        return word
    var left = leaves // 2
    return "(" + _balanced(word, left) + " of " + _balanced("square", leaves - left) + ")"


def _check_limits(word: String, nodes: Int, depth: Int) raises:
    # Every additional leaf contributes itself and one composition. Balance
    # the tree so the node check cannot encounter the depth limit first.
    var leaves = 1 + (64 - nodes) // 2
    var boundary = _balanced(word, leaves)
    if (64 - nodes) % 2:
        boundary += " reflex"
    var admitted = parse(boundary)
    assert_equal(admitted.error, "")
    assert_equal(len(admitted.nodes), 65)  # Includes the index-zero sentinel.
    var overflow = parse(boundary + " reflex")
    assert_equal(
        overflow.error,
        "Mojj syntax at byte " + String(boundary.byte_length() + 1)
        + ": expression exceeds 64 AST nodes",
    )
    var deepest = word
    for _ in range(16 - depth):
        deepest = "square of (" + deepest + ")"
    admitted = parse(deepest)
    assert_equal(admitted.error, "")
    assert_equal(admitted.nodes[admitted.root].depth, 16)
    overflow = parse("square of (" + deepest + ")")
    assert_equal(
        overflow.error,
        "Mojj syntax at byte 7: expression nesting exceeds 16 levels",
    )
    # The source budget applies to the public spelling, not its definition.
    var padded = word
    for _ in range(512 - word.byte_length()):
        padded += " "
    admitted = parse(padded)
    assert_equal(admitted.error, "")
    overflow = parse(padded + " ")
    assert_equal(overflow.error, "Mojj syntax at byte 512: expression exceeds 512 ASCII bytes")


def main() raises:
    comptime assert len(_DERIVED_DEFINITIONS) == 5
    comptime for i in range(len(_DERIVED_DEFINITIONS)):
        comptime entry = _DERIVED_DEFINITIONS[i]
        var word = String(entry.word)
        var phrase = derived_definition(word)
        assert_equal(phrase, String(entry.phrase))
        var phrase_ast = parse(phrase, trace=True)
        assert_equal(phrase_ast.error, "")
        assert_true(phrase_ast.part == Part.VERB)
        # Earlier derived definitions allow stepwise explanations. Requiring
        # that order prevents circular restatements from comparing trivially.
        for token in range(1, len(phrase_ast.tokens)):
            comptime for j in range(len(_DERIVED_DEFINITIONS)):
                comptime other = _DERIVED_DEFINITIONS[j]
                if phrase_ast.name_at(phrase_ast.tokens[token].position) == String(other.word):
                    assert_true(j < i)
        var anchored = parse("  " + word, trace=True)
        assert_equal(anchored.error, "")
        assert_true(anchored.part == Part.VERB)
        for node in range(1, len(anchored.nodes)):
            assert_equal(anchored.nodes[node].position, 2)
        # Explanation preserves the one public token, not internal phrase spans.
        assert_equal(len(anchored.tokens), 2)
        assert_equal(anchored.tokens[1].start, 2)
        assert_equal(anchored.tokens[1].end, 2 + word.byte_length())
        _check(word, phrase)
        _check(word, phrase, "  ")
        _check(word, phrase, "", " of square")
        _check(word, phrase, "square plus ")
        _check(word, phrase, "", " atop square")
        _check(word, phrase, "", " rank 0")
        _check(word, phrase, "", " reflex")
        _check(word, phrase, "", " insert")
        _check(word, phrase, "3 4 ", " 1 2")
        _check(word, phrase, "modifier twice f is f of f\n", " twice")
        _check(word, phrase, "modifier after f is ", " of f\n(3 bind plus) after")
        _check(word, phrase, "", " data")
        _check(word, phrase, "leftData ", " rightData")
        _check_limits(word, len(phrase_ast.nodes) - 1, phrase_ast.nodes[phrase_ast.root].depth)
        # Errors after a built-in retain positions in the original source.
        var bad = parse("  " + word + " of nand 1")
        assert_equal(
            bad.error,
            "Mojj syntax at byte " + String(word.byte_length() + 6)
            + ": 'nand' takes two arguments",
        )
        # Lookup must consume an exact word, including in session mode.
        var similar = word + "Value"
        assert_equal(derived_definition(similar), "")
        var named = parse("  " + similar, session=True)
        assert_equal(named.error, "")
        assert_true(named.nodes[named.root].kind == Kind.NAME)
        assert_equal(named.name_at(named.nodes[named.root].position), similar)
        bad = parse("  " + similar)
        assert_equal(bad.error, "Mojj syntax at byte 2: unknown word '" + similar + "'")
        comptime for j in range(i):
            comptime other = _DERIVED_DEFINITIONS[j]
            assert_true(word != String(other.word))
    assert_equal(derived_definition("square"), "")
    assert_equal(derived_definition("missing"), "")
    # tally restricts valence. times changes the one-input meaning of *.
    var mean = parse(derived_definition("mean"))
    var tally_mean = parse("sum divide tally")
    assert_equal(mean.error, "")
    assert_equal(tally_mean.error, "")
    assert_true(mean.nodes[mean.root].bad_dyad == 0)
    assert_true(tally_mean.nodes[tally_mean.root].bad_dyad != 0)
    var dot = parse(derived_definition("dot"))
    var times_dot = parse("sum . times")
    assert_equal(dot.error, "")
    assert_equal(times_dot.error, "")
    assert_true(_node(dot, dot.root, 0, 100) != _node(times_dot, times_dot.root, 0, 100))
    print("5 built-in definitions: 65 AST contexts and parser limits checked")
