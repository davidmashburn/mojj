"""Explain written source ranges or inspect a static mapped-fold candidate."""
from std.collections import List
from std.sys import argv, exit, stderr
from mojj._mapped_numpy_sum import _supports_mapped_numpy_sum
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


def application_fold(syntax: Syntax, index: Int) -> _FoldPlan:
    var applied = syntax.nodes[index]
    var root = index
    if applied.kind == Kind.MONAD or applied.kind == Kind.DYAD:
        root = applied.a
    var plan = _fold_plan(syntax, root)
    if (
        (applied.kind == Kind.MONAD and plan.input == _FoldPlan.DIFFERENCE)
        or (applied.kind == Kind.DYAD and plan.input != _FoldPlan.DIFFERENCE)
    ):
        return _FoldPlan()
    return plan^


def numpy_fold_map_name(syntax: Syntax, index: Int) -> String:
    var producer = syntax.nodes[syntax.nodes[index].b]
    if producer.kind == Kind.SQUARE:
        return "square"
    if producer.kind == Kind.REFLEX:
        return "times reflex"
    return syntax.name_at(producer.position)


def explain_numpy_plan(syntax: Syntax, index: Int):
    var mean = syntax.nodes[syntax.nodes[index].a].kind == Kind.NUMPY_MEAN
    print("Possible implementation for a NumPy mapped " + ("mean" if mean else "sum"))
    print("  Requires one non-scalar Float64 array with valid storage.")
    print("  Map each value with `" + numpy_fold_map_name(syntax, index) + "`.")
    print("  Reduce all mapped values with NumPy's pairwise grouping.")
    if mean:
        print("  Divide by the element count. An empty mean gives NaN.")
    print("  If quieted NaN signs or payloads disagree, replay the written expression.")
    print("Other inputs use the written expression. No input was evaluated.")


def operator_token(syntax: Syntax, index: Int, verb_only: Bool = False) -> String:
    # A derived verb can span several tokens. Show its operator without
    # exposing offsets into a session's internally qualified source.
    var position = syntax.nodes[index].position
    var anchor = String()
    for token in syntax.tokens:
        if verb_only and token.part != Part.VERB:
            continue
        if token.part != Part.MARK and token.start == position:
            for j in range(token.start, token.end):
                anchor += String(chr(syntax.byte(j)))
            break
    return anchor^


def explain_plan(syntax: Syntax, plan: _FoldPlan) raises:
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
    for index in plan.after:
        var anchor = operator_token(syntax, index)
        if anchor:
            print("  Apply the outer verb at `" + anchor + "`.")
    print("Other inputs use the written expression. No input was evaluated.")


def explain_applications(syntax: Syntax, index: Int, mut shown: List[Int]) raises:
    var applied = syntax.nodes[index]
    var call = applied.kind == Kind.MONAD or applied.kind == Kind.DYAD
    if not call and index != syntax.root:
        return
    var plan = application_fold(syntax, index)
    var verb = applied.a if call else index
    var pairwise = (
        applied.kind != Kind.DYAD and syntax.nodes[verb].bad_monad == 0
        and _supports_mapped_numpy_sum(syntax, verb)
    )
    if plan.input != _FoldPlan.NONE or pairwise:
        # Report the outermost match on each independent noun branch once.
        for previous in shown:
            if previous == index:
                return
        shown.append(index)
        if index != syntax.root:
            var heading = "Nested application " + String(len(shown))
            var operator = applied.a
            while syntax.nodes[operator].kind == Kind.COMPOSE:
                operator = syntax.nodes[operator].a
            var anchor = operator_token(syntax, operator, verb_only=True)
            if anchor:
                heading += " at `" + anchor + "`"
            print(heading)
        if pairwise:
            explain_numpy_plan(syntax, verb)
        else:
            explain_plan(syntax, plan)
    elif call:
        # As in _Value and _Read, only noun operands execute independently.
        # Rank and other verb combinators may change the calling context.
        explain_applications(syntax, applied.b, shown)
        if applied.kind == Kind.DYAD:
            explain_applications(syntax, applied.c, shown)


def explain_folds(var syntax: Syntax) raises:
    syntax = _lower(syntax^)
    var shown = List[Int]()
    explain_applications(syntax, syntax.root, shown)
    if len(shown) == 0:
        print("No mapped sum or mean at the phrase root. A smaller expression may still qualify.")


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
