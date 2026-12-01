"""Emit the written token and reduction ranges of a single Mojj phrase."""
from std.collections import List
from std.sys import exit, stderr
from mojj._syntax import Kind, Part, _space, parse


def token_role(part: Part) -> String:
    if part == Part.VERB:
        return "verb"
    if part == Part.NOUN:
        return "noun"
    if part == Part.OPEN or part == Part.CLOSE:
        return "group"
    return "modifier"


def group_role(kind: Kind) raises -> String:
    if kind == Kind.MONAD:
        return "monad"
    if kind == Kind.DYAD:
        return "dyad"
    if kind == Kind.HOOK:
        return "hook"
    if kind == Kind.FORK:
        return "fork"
    raise Error("unknown written group")


def span(role: String, start: Int, end: Int) -> String:
    # Only the fixed role names and integer offsets enter this JSON.
    return '["' + role + '",' + String(start) + "," + String(end) + "]"


def main() raises:
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    var syntax = parse(source^, session=True, trace=True)
    if syntax.error:
        print(syntax.error, file=stderr)
        exit(1)
    var tokens = List[String]()
    for i in range(1, len(syntax.tokens)):
        var token = syntax.tokens[i]
        var node = syntax.nodes[token.node]
        if (node.kind == Kind.NUMPY_DIFF or node.kind == Kind.NUMPY_SUM) and node.a != 0:
            var word_end = token.start + syntax.name_at(token.start).byte_length()
            tokens.append(span("verb", token.start, word_end))
            var axis_start = word_end
            while _space(syntax.byte(axis_start)):
                axis_start += 1
            tokens.append(span("axis", axis_start, token.end))
        else:
            tokens.append(span(token_role(token.part), token.start, token.end))
    var groups = List[String]()
    for group in syntax.groups:
        groups.append(span(group_role(group.kind), group.start, group.end))
    print('{"tokens":[', ",".join(tokens), '],"groups":[', ",".join(groups), "]}", sep="")
