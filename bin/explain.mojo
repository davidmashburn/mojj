"""Explain written source ranges or inspect a static mapped-fold candidate."""
from std.collections import List
from std.sys import argv, exit, stderr
from mojj._optimizer import _FoldPlan, _fold_plan, _lower
from mojj._session import captures_noun, validate_name
from mojj._syntax import GroupKind, Kind, Part, Syntax, _space, derived_definition, parse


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


def fold_map_name(kind: Kind) raises -> String:
    if kind == Kind.SQUARE:
        return "square (value * value)"
    if kind == Kind.DOUBLE:
        return "double (value + value)"
    if kind == Kind.MATCH_HALVE:
        return "halve (value * 0.5)"
    if kind == Kind.MAGNITUDE_RESIDUE:
        return "absolute value"
    if kind == Kind.DIVIDE:
        return "reciprocal (1 / value)"
    raise Error("unknown fold map")


def explain_folds(var syntax: Syntax) raises:
    # Share the evaluator's lowering and selector; this is not a dispatch trace.
    syntax = _lower(syntax^)
    var root = syntax.root
    var applied = syntax.nodes[root]
    if applied.kind == Kind.MONAD or applied.kind == Kind.DYAD:
        root = applied.a
    var plan = _fold_plan(syntax, root)
    if (
        plan.input == _FoldPlan.NONE
        or (applied.kind == Kind.MONAD and plan.input == _FoldPlan.DIFFERENCE)
        or (applied.kind == Kind.DYAD and plan.input != _FoldPlan.DIFFERENCE)
    ):
        print("No mapped sum or mean at the phrase root. A smaller expression may still qualify.")
        return
    print("Possible implementation for a mapped " + ("mean" if plan.mean else "sum"))
    if plan.input == _FoldPlan.DIFFERENCE:
        print("  Requires a left Float64 vector and a right Float64 scalar or equal-length vector.")
        print("  Subtract the right input from the left, element by element.")
    else:
        print("  Requires one Float64 vector.")
        if plan.input == _FoldPlan.CENTERED:
            print("  Compute the input mean, then subtract it from each value.")
    for op in plan.maps:
        print("  Map each value with " + fold_map_name(op) + ".")
    print("  Add from right to left" + (", then divide by the input length." if plan.mean else "."))
    print("  If the total is NaN, replay the written expression before any outer steps.")
    # A derived verb can span several tokens. Identify its operator rather
    # than reporting offsets into a session's internal qualified source.
    for i in range(len(plan.after)):
        var position = syntax.nodes[plan.after[i]].position
        for token in syntax.tokens:
            if token.part != Part.MARK and token.start == position:
                var anchor = String()
                for j in range(token.start, token.end):
                    anchor += String(chr(syntax.byte(j)))
                print("  Apply the outer verb at `" + anchor + "`.")
                break
    print("Other inputs use the written expression. No input was evaluated.")


def main() raises:
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    var args = argv()
    if len(args) == 2 and args[1] == "--definition":
        print(derived_definition(source))
        return
    var checking = len(args) == 4 and args[1] == "--check-binding"
    var syntax = parse(source^, session=True, trace=not checking)
    if syntax.error:
        print(syntax.error, file=stderr)
        exit(1)
    if checking:
        # The CLI falls back to assign_phrase for any other outcome.
        if syntax.part == Part.VERB and not captures_noun(syntax):
            validate_name(args[2])
            if args[2] != args[3]:
                validate_name(args[3])
            print("verb")
        return
    if len(args) > 1 and args[1] == "--folds":
        explain_folds(syntax^)
        return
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
