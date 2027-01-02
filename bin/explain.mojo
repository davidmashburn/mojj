"""Explain written source ranges or inspect a static mapped-fold candidate."""
from std.collections import List
from std.sys import argv, exit, stderr
from mojj._axis_reductions import REDUCTIONS, reduction_index
from mojj._mapped_numpy_truth import _composed_truth_kind
from mojj.numpy_truth import _Truth
from mojj._scientific_names import scientific_name
from mojj._recipes import (
    _GROW, _SLOTS, _ADD_AXIS, _WIDTHS, _BODIES, _BROADCAST_LEFT, _DROP_DIRECTION, _DROP_WIDTHS, _PAIR_MIN, _PANELS, _RECIPES,
    _collect_body, _definition_index, _recipe_index, _recipe_axis, _recipe_reduction,
)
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
    var producer = syntax.nodes[index]
    if producer.kind == Kind.SQUARE:
        return "square"
    if producer.kind == Kind.REFLEX:
        return "times reflex"
    return syntax.name_at(producer.position)


def explain_numpy_plan(syntax: Syntax, plan: _FoldPlan) raises:
    var mean = plan.mean
    print("Possible implementation for a NumPy mapped " + ("mean" if mean else "sum"))
    print("  Requires one non-scalar Float64 array with valid storage.")
    for op in plan.maps:
        print("  Map each value with " + fold_map_name(op) + ".")
    print("  Map each value with `" + numpy_fold_map_name(syntax, plan.producer) + "`.")
    print("  Reduce all mapped values with NumPy's pairwise grouping.")
    if mean:
        print("  Divide by the element count. An empty mean gives NaN.")
    print("  If quieted NaN signs or payloads disagree, replay the written expression.")


def explain_truth_plan(syntax: Syntax, root: Int, kind: Int):
    var composition = syntax.nodes[root]
    var consumer = syntax.nodes[composition.a]
    var reduction = syntax.name_at(consumer.position)
    var axis = _recipe_axis(syntax, root)
    if axis:
        reduction += " axis " + String(axis.value()).replace("-", "_")
    print("Possible implementation for `" + reduction + "`")
    var predicate = syntax.name_at(syntax.nodes[composition.b].position)
    var matched = _recipe_index(syntax, composition.b)
    comptime for i in range(len(_RECIPES)):
        comptime entry = _RECIPES[i]
        if matched == i:
            predicate = String(entry.word)
            print("  Recognize `" + String(entry.phrase) + "` as `" + predicate + "`.")
    var scope = "each lane" if axis else "the whole input"
    print("  Test `" + predicate + "` over " + scope + " without building a Bool mask.")
    if kind == _Truth.ANY:
        print("  Stop at the first true result. An empty reduction gives false.")
    elif kind == _Truth.ALL:
        print("  Stop at the first false result. An empty reduction gives true.")
    else:
        print("  Count true results. An empty reduction gives zero.")
    if axis:
        print("  Strided lanes may use the written mask.")
        if consumer.kind == Kind.NUMPY_SUM:
            print("  Empty Bool inputs use the written sum to preserve size checks.")
    print("No input was evaluated.")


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


def explain_outer_steps(syntax: Syntax, plan: _FoldPlan):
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
    var root = applied.a if applied.kind == Kind.MONAD else index
    var truth = _composed_truth_kind(syntax, root)
    if plan.input != _FoldPlan.NONE or truth:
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
        if truth:
            explain_truth_plan(syntax, root, truth.value())
            return
        if plan.input == _FoldPlan.PAIRWISE:
            explain_numpy_plan(syntax, plan)
        else:
            explain_plan(syntax, plan)
        explain_outer_steps(syntax, plan)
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
        print("No mapped reduction at the phrase root. A smaller expression may still qualify.")


def explain_body(syntax: Syntax):
    """Follow named definitions in the original, unoptimized parse."""
    var root = syntax.root
    var call = syntax.nodes[root].kind
    if call == Kind.MONAD or call == Kind.DYAD:
        root = syntax.nodes[root].a
    elif syntax.part == Part.VERB:
        # Bare shared glyphs keep their one-argument reading by default.
        call = Kind.MONAD if _definition_index(syntax, root) >= 0 else Kind.DYAD
    else:
        print("No reference body for this verb or outer call.")
        return
    var selected = _definition_index(syntax, root, call)
    if selected < 0:
        print("No reference body for this verb or outer call.")
        return

    # Each body can only call earlier definitions. Walking backwards finds
    # the closure in one pass, even when several words use the same helper.
    var axis = _recipe_axis(syntax, root)
    var needed = List[Bool](length=comptime(len(_BODIES)), fill=False)
    needed[selected] = True
    var paired = False
    comptime for offset in range(len(_BODIES)):
        comptime i = len(_BODIES) - 1 - offset
        comptime entry = _BODIES[i]
        comptime if entry.whole_input_only():
            if axis:
                needed[i] = False
        if needed[i]:
            paired = paired or entry.paired_bits()
            var body = parse(String(entry.phrase))
            var dependencies = List[Int]()
            if not _collect_body(body, body.root, entry.call, dependencies):
                print("Unsupported reference construction in " + String(entry.word))
                return
            comptime if entry.integral_phrase:
                var integral = parse(String(entry.integral_phrase.value()))
                if not _collect_body(integral, integral.root, entry.call, dependencies):
                    print("Unsupported reference construction in " + String(entry.word))
                    return
            comptime if entry.boolean_phrase:
                var boolean = parse(String(entry.boolean_phrase.value()))
                if not _collect_body(boolean, boolean.root, entry.call, dependencies):
                    print("Unsupported reference construction in " + String(entry.word))
                    return
            for child in dependencies:
                needed[child] = True

    print("Reference definitions for " + ("one argument" if call == Kind.MONAD else "two arguments"))
    comptime for i in range(len(_BODIES)):
        comptime entry = _BODIES[i]
        if needed[i]:
            var prefix = "  " + String(entry.word) + " is "
            comptime if entry.word == "drop":
                print("  Convert the counts to an integer list first.")
                print("  widths is " + String(_DROP_WIDTHS))
                print("  direction is " + String(_DROP_DIRECTION))
                print("  shifted is left plus (direction times widths)")
                print("  crossed is left (unequal bind numpy.signbit) shifted")
                print("  retained is shifted times crossed")
                print(prefix + "retained take right")
            elif entry.word == "iota":
                print("  grow is " + String(_GROW))
                print("  slots is " + String(_SLOTS))
                print("  digits is numpy.absolute of behead of (grow insert) of (slots append (min bind _1))")
                print("  extendGrid is ravel of (((digits of left) times (tally of right)) (plus table) right)")
                print("  offsets is (extendGrid insert) of (append bind 0) of ravel")
                print(prefix + "(numpy.absolute of ravel) reshape offsets")
                print("  Use signed Int64 extents. Framed controls, empty grids and large folds use native iota.")
            elif entry.word == "transpose":
                print("  addAxis is " + String(_ADD_AXIS))
                print("  widths is " + String(_WIDTHS))
                print("  addresses is (addAxis insert) of widths")
                print(prefix + "addresses gather ravel")
                print("  Use native transpose for identity permutations, empty arrays or oversized grids.")
            elif entry.word == "numpy.min":
                print("  least is min insert")
                print("  signs is 1.0 bind numpy.copysign")
                print(prefix + "(least numpy.copysign (least of signs)) of ravel")
                print("  The second minimum makes negative zero win ties. Empty inputs and NaNs use native numpy.min.")
            elif entry.word == "numpy.minimum":
                print("  broadcastLeft is " + String(_BROADCAST_LEFT))
                print("  pairMin is " + String(_PAIR_MIN))
                print(prefix + "broadcastLeft pairMin (broadcastLeft reflex)")
                print("  A signaling NaN on the right selects native minimum to preserve exception flags.")
            elif entry.word == "numpy.mean" or entry.word == "numpy.var":
                print(prefix + String(entry.phrase))
                if entry.word == "numpy.mean":
                    print("  Empty arrays use native numpy.mean.")
                else:
                    print("  Empty arrays and nonfinite inputs use native numpy.var.")
            elif entry.word == "numpy.trapezoid":
                print("  panels is " + String(_PANELS))
                print("  totalArea is numpy.sum of panels")
                print(prefix + "totalArea rank 1")
                print("  Empty arrays and nonfinite samples use native numpy.trapezoid.")
            elif entry.word == "numpy.diff":
                print(prefix + String(entry.phrase) + " for Float64 and Int64")
                print(prefix + String(entry.boolean_phrase.value()) + " for Bool")
                print("  Empty arrays and Int64 overflow use native numpy.diff. Int64 differences wrap.")
            elif entry.word == "plus" and entry.call == Kind.DYAD:
                print("  Pair atoms by leading agreement. A Float64 operand promotes the other atom before addition.")
                print(prefix + String(entry.phrase) + " for finite Float64 pairs")
                print("  Nonfinite pairs use native addition.")
                print("  reflect is _1 bind minus")
                print(prefix + "reflect of ((reflect of left) minus right) for Int64 and Bool pairs")
            elif entry.word == "numpy.divide":
                print("  Pair Float64 atoms by trailing-axis broadcasting.")
                print(prefix + String(entry.phrase))
            elif entry.word == "numpy.add" or entry.word == "numpy.subtract" or entry.word == "numpy.multiply":
                print("  Pair atoms by trailing-axis broadcasting. A mask paired with an integer supplies zero or one.")
                print(prefix + String(entry.phrase) + " for numeric pairs")
                comptime if entry.boolean_phrase:
                    print(prefix + String(entry.boolean_phrase.value()) + " for two masks")
                else:
                    print("  Two masks cannot be subtracted.")
                print("  On Int64 overflow, retry the whole operation with wraparound.")
            elif entry.integral_phrase:
                print(prefix + String(entry.phrase) + " for Float64")
                comptime if entry.boolean_phrase:
                    print(prefix + String(entry.integral_phrase.value()) + " for Int64")
                    print(prefix + String(entry.boolean_phrase.value()) + " for Bool")
                else:
                    print(prefix + String(entry.integral_phrase.value()) + " for other accepted inputs")
                comptime if entry.word == "sign" or entry.word == "numpy.sign":
                    print("  A signaling NaN selects native " + String(entry.word) + " to preserve exception flags.")
            else:
                print(prefix + String(entry.phrase))
                comptime if entry.word == "scipy.special.log_expit":
                    print("  A NaN selects native log_expit to preserve its result bits and exception flags.")
    if paired:
        print("  Boolean words check each pair of atoms first. On bits, less bind 1 means not.")
    if axis:
        print("  Each reduction uses axis " + String(axis.value()).replace("-", "_") + ".")
    print("  No input was evaluated.")


def explain_recipe(var syntax: Syntax):
    var root = syntax.root
    var call = syntax.nodes[root].kind
    if call == Kind.DYAD:
        root = syntax.nodes[root].a
    elif call == Kind.MONAD:
        var outer = syntax.nodes[root].a
        syntax = _lower(syntax^)
        root = syntax.nodes[root].a
        # A fused mask reduction can still have a named outer definition.
        var lowered = syntax.nodes[syntax.root].kind
        if root != outer and _recipe_index(syntax, root, lowered) < 0:
            root = outer
        else:
            call = lowered
    if not show_recipe(syntax, root, call, include_native=True):
        print("No checked recipe for this verb or outer call.")


def show_recipe(syntax: Syntax, root: Int, call: Kind, include_native: Bool) -> Bool:
    var node = syntax.nodes[root]
    var matched = -1 if call == Kind.DYAD else _recipe_index(syntax, root)
    if matched < 0 and call != Kind.MONAD:
        matched = _recipe_index(syntax, root, Kind.DYAD)
    # One native word may implement several distinct phrases.
    var found = False
    comptime for i in range(len(_RECIPES)):
        comptime entry = _RECIPES[i]
        comptime target = entry.target_kind()
        comptime forwards_axis = entry.forwards_axis()
        if matched == i or (
            include_native and (call not in (Kind.MONAD, Kind.DYAD) or call == entry.call)
            and node.kind == target
            and syntax.name_at(node.position) == entry.word
            and (not node.a or forwards_axis)
        ):
            var suffix = String()
            var phrase = String(entry.phrase)
            comptime if forwards_axis:
                comptime pattern = parse(String(entry.phrase))
                comptime reduction = _recipe_reduction(pattern, pattern.root)
                comptime assert reduction >= 0
                var axis = _recipe_axis(syntax, root)
                if axis:
                    suffix = " axis " + String(axis.value()).replace("-", "_")
                    comptime for j in range(1, len(pattern.nodes)):
                        comptime if pattern.nodes[j].kind.accepts_axis():
                            comptime word = pattern.name_at(pattern.nodes[j].position)
                            phrase = phrase.replace(word, word + suffix)
            print(String(entry.word) + suffix + " can evaluate")
            print("  " + phrase)
            comptime index = reduction_index(scientific_name(String(entry.word)))
            comptime if target == Kind.NUMPY_SEARCHSORTED:
                print("  Ascending Int64 vector on the left, Int64 keys on the right. Count strictly smaller rows.")
            elif target == Kind.PLUS:
                comptime if entry.reflects_integers():
                    print("  Two Int64 or Bool arguments. Overflow keeps the subtraction error.")
                else:
                    print("  A finite Float64 right argument and a finite numeric left argument.")
            elif target == Kind.EQUAL:
                print("  Compare agreeing arguments with tolerance. A NaN is unequal even to itself.")
            elif target == Kind.STITCH:
                print("  Append corresponding items for nonempty inputs with agreeing frames and representable rows.")
            elif target == Kind.LAMINATE:
                print("  Stack both arguments as items. A scalar extends to the other item's shape.")
            elif target == Kind.TALLY:
                print("  One nonnegative Int64 count per leading item of a nonscalar right argument.")
            elif target == Kind.NUMPY_DIFF:
                comptime if entry.difference_op() == Kind.UNEQUAL:
                    print("  Compare adjacent items along the last axis of a nonempty Bool array.")
                elif entry.difference_op() == Kind.MINUS:
                    print("  Subtract adjacent items along the last axis of a nonempty Float64 array.")
                else:
                    print("  Subtract along the last axis of a nonempty Float64 or Int64 array. Int64 wraps.")
            elif entry.uses_integer_atoms():
                print("  Flatten one Bool or Int64 argument. Widen Bool and wrap arithmetic in Int64.")
            elif target == Kind.RAVEL_APPEND:
                print("  Flatten a nonscalar array directly. A leading axis of length one keeps every atom in order.")
            elif target == Kind.HEAD:
                print("  Select the first item. Fill one item if the leading axis is empty.")
            elif target == Kind.TAIL:
                print("  Select the last item. Fill one item if the leading axis is empty.")
            elif target == Kind.REVERSE_ROTATE:
                print("  Reverse leading items using one signed iota index per atom.")
            elif target == Kind.IOTA:
                print("  Count directly for an Int64 atom or list with nonzero widths and a representable intermediate grid.")
            elif target == Kind.TRANSPOSE:
                print("  Reverse the axis order directly for nonempty arrays of rank two or higher with a representable address grid.")
            elif target == Kind.NUMPY_FLIP:
                print("  Reverse all axes by reversing the flattened atoms and restoring the shape.")
            elif target == Kind.NUMPY_TAKE:
                print("  Int64 indices on the right select atoms from the flattened left argument.")
            elif target == Kind.SCIENTIFIC_DYAD:
                print("  Two Float64 arguments with compatible trailing dimensions.")
                comptime if entry.word == "numpy.minimum":
                    print("  A signaling NaN on the right keeps the written pair reduction.")
            elif target == Kind.NUMPY_TRAPEZOID:
                comptime if entry.whole_input_only:
                    print("  Sum panels within each last-axis row of a nonempty finite Float64 array.")
                else:
                    print("  One finite Float64 vector. Add panel areas with a pairwise sum.")
            elif target == Kind.SCIPY_INTEGRATE_CUMULATIVE_TRAPEZOID:
                print("  One nonempty finite Float64 vector. Accumulate panel areas from left to right.")
            elif target == Kind.NUMPY_MEAN:
                print("  Divide the pairwise sum by the full atom count on nonempty Float64 inputs.")
            elif target == Kind.NUMPY_VAR:
                print("  Average squared deviations from the whole mean on nonempty finite Float64 inputs.")
            elif target == Kind.NUMPY_MIN:
                print("  One nonempty Float64 array without NaNs. Other inputs keep the two written folds.")
            elif entry.word == "numpy.nanmin":
                print("  One nonempty Float64 array. A signaling NaN keeps the written reductions.")
            elif entry.word == "scipy.special.log_expit":
                print("  One Float64 argument without NaNs. A NaN keeps the written subtraction.")
            elif entry.int64_only:
                print("  One Int64 argument. The smallest integer wraps to itself.")
            elif entry.wraps_square():
                print("  Square Float64 or wrap Int64. Boolean inputs keep the written self-AND.")
            elif entry.uses_float_sign() or (
                target != Kind.SCIENTIFIC_PREDICATE and (index < 0 or not REDUCTIONS[index].truth_kind)
            ):
                print("  One Float64 argument. The phrase keeps its own errors on other inputs.")
            else:
                print("  One Bool, Int64 or Float64 argument.")
            print("  No input was evaluated.")
            found = True
    return found


def visit_recipes(syntax: Syntax, index: Int, call: Kind, mut seen: List[Bool]) -> Int:
    # A shared verb can receive one argument in one place and two elsewhere.
    var slot = 2 * index + Int(call == Kind.DYAD)
    if seen[slot]:
        return 0
    seen[slot] = True
    var node = syntax.nodes[index]
    if node.kind in (Kind.MONAD, Kind.DYAD):
        var count = visit_recipes(syntax, node.a, node.kind, seen)
        count += visit_recipes(syntax, node.b, syntax.nodes[node.b].kind, seen)
        if node.kind == Kind.DYAD:
            count += visit_recipes(syntax, node.c, syntax.nodes[node.c].kind, seen)
        return count
    if show_recipe(syntax, index, call, include_native=False):
        return 1
    if node.kind == Kind.COMPOSE:
        var count = visit_recipes(syntax, node.a, Kind.MONAD, seen)
        count += visit_recipes(syntax, node.b, call, seen)
        return count
    return 0


def explain_recipes(var syntax: Syntax):
    syntax = _lower(syntax^)
    var seen = List[Bool](length=2 * len(syntax.nodes), fill=False)
    var count = visit_recipes(syntax, syntax.root, Kind.MONAD, seen)
    if syntax.part == Part.VERB:
        count += visit_recipes(syntax, syntax.root, Kind.DYAD, seen)
    if not count:
        print("No checked phrases found in compositions or calls.")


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
    if len(args) > 1 and args[1] == "--body":
        explain_body(syntax)
        return
    if len(args) > 1 and args[1] == "--recipe":
        explain_recipe(syntax^)
        return
    if len(args) > 1 and args[1] == "--recipes":
        explain_recipes(syntax^)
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
