"""Emit the written token and reduction ranges of a single Mojj phrase."""
from std.collections import List
from std.sys import exit, stderr
from mojj._syntax import GroupKind, Part, _space, parse


def token_role(part: Part) raises -> String:
    if part == Part.VERB:
        return "verb"
    if part == Part.NOUN:
        return "noun"
    if part == Part.OPEN or part == Part.CLOSE:
        return "group"
    if part == Part.ADVERB:
        return "adverb"
    if part == Part.CONJUNCTION:
        return "conjunction"
    raise Error("unknown written token")


def group_role(kind: GroupKind) raises -> String:
    if kind == GroupKind.MONAD:
        return "monad"
    if kind == GroupKind.DYAD:
        return "dyad"
    if kind == GroupKind.HOOK:
        return "hook"
    if kind == GroupKind.FORK:
        return "fork"
    if kind == GroupKind.DERIVED_VERB:
        return "derived-verb"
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
    var groups = List[String]()
    var tokens = List[String]()
    for i in range(1, len(syntax.tokens)):
        var token = syntax.tokens[i]
        var node = syntax.nodes[token.node]
        if node.kind.accepts_axis() and node.a != 0:
            var word_end = token.start + syntax.name_at(token.start).byte_length()
            tokens.append(span("verb", token.start, word_end))
            var axis_start = word_end
            while _space(syntax.byte(axis_start)):
                axis_start += 1
            var axis_end = axis_start + syntax.name_at(axis_start).byte_length()
            tokens.append(span("conjunction", axis_start, axis_end))
            tokens.append(span("noun", syntax.nodes[node.a].position, token.end))
            groups.append(span(group_role(GroupKind.DERIVED_VERB), token.start, token.end))
        else:
            tokens.append(span(token_role(token.part), token.start, token.end))
    for group in syntax.groups:
        groups.append(span(group_role(group.kind), group.start, group.end))
    print('{"tokens":[', ",".join(tokens), '],"groups":[', ",".join(groups), "]}", sep="")
