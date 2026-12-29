"""Lower a few whole-array idioms while retaining the original description AST."""

from std.collections import List

from ._float64 import _rounded_intermediate, _rounded_product
from ._recipes import _MAX_RECIPE_STAGES, _Patterns, _edge, _recipe_call_end, _recipe_span
from ._mapped_numpy_truth import _mapped_truth_kind
from ._syntax import Kind, MAX_AST_NODES, Node, Syntax, parse
from .core import ScalarOp
from .nouns import Noun
from .numpy_unary import _MappedUnaryRegistry, _WordSquare
from ._verb_base import _float_divide


def _is_sum(ast: Syntax, index: Int) -> Bool:
    var n = ast.nodes[index]
    return n.kind == Kind.INSERT and ast.nodes[n.a].kind == Kind.PLUS


def _is_sum_product(ast: Syntax, index: Int) -> Bool:
    var n = ast.nodes[index]
    return n.kind == Kind.DOT and _is_sum(ast, n.a) and ast.nodes[n.b].kind == Kind.TIMES


def _is_mean(ast: Syntax, index: Int) -> Bool:
    var op = ast.nodes[index]
    return (
        op.kind == Kind.FORK and _is_sum(ast, op.a)
        and ast.nodes[op.b].kind == Kind.DIVIDE
        and ast.nodes[op.c].kind == Kind.TALLY
    )


def _is_pair_mean(ast: Syntax, index: Int) -> Bool:
    var n = ast.nodes[index]
    return n.kind == Kind.PREFIX and _is_mean(ast, n.a)


def _is_map(kind: Kind) -> Bool:
    # Total Float64 maps. A throwing map could change which error is seen
    # when a fused right fold traverses the input in reverse.
    return kind in (
        Kind.SQUARE, Kind.DOUBLE, Kind.MATCH_HALVE, Kind.MAGNITUDE_RESIDUE, Kind.DIVIDE,
    )


struct _FoldPlan(Copyable, Movable):
    """Ordered elementwise maps, one reduction and any remaining outer verbs."""
    comptime NONE = 0
    comptime VALUES = 1
    comptime CENTERED = 2
    comptime DIFFERENCE = 3
    comptime PAIRWISE = 4

    var input: Int
    var maps: List[Kind]
    var producer: Int  # Final registered map for a NumPy reduction.
    var mean: Bool
    var after: List[Int]

    def __init__(out self):
        self.input = Self.NONE
        self.maps = List[Kind]()
        self.producer = -1
        self.mean = False
        self.after = List[Int]()


def _fold_map(ast: Syntax, index: Int) -> Optional[Kind]:
    # Word roles matter: nand, nor and match share primitive kinds with
    # square, double and halve, but cannot be called as monads.
    var n = ast.nodes[index]
    if n.bad_monad != 0:
        return None
    if _is_map(n.kind):
        return n.kind
    if n.kind == Kind.REFLEX:
        var inner = ast.nodes[n.a].kind
        if inner == Kind.TIMES:
            return Kind.SQUARE
        if inner == Kind.PLUS:
            return Kind.DOUBLE
    return None


def _mapped_numpy_producer(ast: Syntax, index: Int) -> Int:
    var producer = ast.nodes[index]
    if _fold_map(ast, index) == Kind.SQUARE:
        return _MappedUnaryRegistry.index(_WordSquare.describe())
    if producer.kind == Kind.SCIENTIFIC_UNARY:
        return _MappedUnaryRegistry.index(ast.name_at(producer.position))
    return -1


def _mapped_numpy_consumer(ast: Syntax, index: Int) -> Bool:
    var consumer = ast.nodes[index]
    return consumer.kind in (Kind.NUMPY_SUM, Kind.NUMPY_MEAN) and consumer.a == 0


def _fold_stages(ast: Syntax, index: Int, mut stages: List[Int]) -> Bool:
    # Only whole-result composition is associative here. A modifier such
    # as "f of f" can share both children and double the expanded length
    # at each level. Keep an unrolled plan within the source node budget.
    if len(stages) >= MAX_AST_NODES:
        return False
    var n = ast.nodes[index]
    if n.kind == Kind.COMPOSE:
        return _fold_stages(ast, n.b, stages) and _fold_stages(ast, n.a, stages)
    stages.append(index)
    return True


def _fold_plan(ast: Syntax, index: Int) -> _FoldPlan:
    var none = _FoldPlan()
    if ast.error != "" or ast.nodes[index].kind != Kind.COMPOSE:
        return none^
    var stages = List[Int]()
    if not _fold_stages(ast, index, stages):
        return none^

    var input = _FoldPlan.VALUES
    var first = 0
    var prepare = ast.nodes[stages[0]]
    if prepare.kind == Kind.MINUS and prepare.bad_dyad == 0:
        input = _FoldPlan.DIFFERENCE
        first = 1
    elif (
        prepare.kind == Kind.FORK and prepare.bad_monad == 0
        and ast.nodes[prepare.a].kind == Kind.RIGHT
        and ast.nodes[prepare.b].kind == Kind.MINUS
        and _is_mean(ast, prepare.c)
    ):
        input = _FoldPlan.CENTERED
        first = 1
    if len(stages) < first + 2:
        return none^

    # Stages are in execution order, from the innermost map out.
    var maps = List[Kind]()
    var next = first
    var producer = -1
    while next < len(stages):
        # Only a registered final map establishes the range assumptions of
        # the pairwise NaN guard. Earlier maps round in their written order.
        if (
            input == _FoldPlan.VALUES and next + 1 < len(stages)
            and _mapped_numpy_consumer(ast, stages[next + 1])
            and _mapped_numpy_producer(ast, stages[next]) >= 0
        ):
            producer = stages[next]
            input = _FoldPlan.PAIRWISE
            next += 1
            break
        var op = _fold_map(ast, stages[next])
        if not op:
            break
        maps.append(op.value())
        next += 1
    if (len(maps) == 0 and producer < 0) or next == len(stages):
        return none^
    var reduce = stages[next]
    if producer < 0 and not (_is_sum(ast, reduce) or _is_mean(ast, reduce)):
        return none^
    # Input categories also state the call for which the plan is valid.
    # In particular, a leading minus is a dyadic difference, not negation.
    if input == _FoldPlan.DIFFERENCE:
        if ast.nodes[index].bad_dyad != 0:
            return none^
    elif ast.nodes[index].bad_monad != 0:
        return none^

    var plan = _FoldPlan()
    plan.input = input
    plan.maps = maps^
    plan.producer = producer
    plan.mean = ast.nodes[reduce].kind == Kind.NUMPY_MEAN if producer >= 0 else _is_mean(ast, reduce)
    for i in range(next + 1, len(stages)):
        if ast.nodes[stages[i]].bad_monad != 0:
            return none^
        plan.after.append(stages[i])
    return plan^


def _mapped_reduction(ast: Syntax, index: Int) -> Bool:
    var n = ast.nodes[index]
    return (
        n.kind == Kind.COMPOSE and _is_map(ast.nodes[n.b].kind)
        and (_is_sum(ast, n.a) or _is_mean(ast, n.a))
    )


def _same_input(ast: Syntax, left: Int, right: Int) -> Bool:
    if left == right:
        return True
    var x = ast.nodes[left]
    var y = ast.nodes[right]
    if x.kind != Kind.NAME or y.kind != Kind.NAME:
        return False
    return ast.name_at(x.position) == ast.name_at(y.position)


def _composed(mut ast: Syntax, outer: Int, inner: Int) -> Int:
    var index = len(ast.nodes)
    var node = Node(Kind.COMPOSE, ast.nodes[outer].position, outer, inner)
    node.bad_monad = max(ast.nodes[outer].bad_monad, ast.nodes[inner].bad_monad)
    node.bad_dyad = max(ast.nodes[outer].bad_monad, ast.nodes[inner].bad_dyad)
    ast.nodes.append(node)
    return index


def _compose_calls(mut ast: Syntax, index: Int, end: Int) -> Int:
    var call = ast.nodes[index]
    if index == end:
        return call.a
    var tail = _compose_calls(ast, call.b, end)
    return _composed(ast, call.a, tail)


def _outside(mut ast: Syntax, index: Int, outer: Bool, mut count: Int) -> Int:
    # Strip the matched edge and share every untouched subtree.
    if not count:
        return index
    var n = ast.nodes[index]
    if n.kind != Kind.COMPOSE:
        count -= 1
        return 0
    var near = _outside(ast, n.b if outer else n.a, outer, count)
    var far = _outside(ast, n.a if outer else n.b, outer, count)
    if not near:
        return far
    return _composed(ast, far, near) if outer else _composed(ast, near, far)


# Shared branches can expose a fresh match at every join. Cap the retained
# tree even when every match needs a long path of new composition nodes.
comptime _RECIPE_NODE_FACTOR = 4


def _group_recipe(mut ast: Syntax, index: Int, mut patterns: _Patterns, limit: Int) -> Bool:
    """Return whether doubling this node again cannot expose a new match."""
    if len(ast.nodes) >= limit:
        return False
    var n = ast.nodes[index]
    if ast.nodes[n.a].kind != Kind.COMPOSE and ast.nodes[n.b].kind != Kind.COMPOSE:
        return False
    var outer = List[Int]()
    var inner = List[Int]()
    _edge(ast, n.a, True, outer)
    _edge(ast, n.b, False, inner)
    var left, right = _recipe_span(ast, outer, inner, patterns)
    # With full windows, doubling f of f again presents the same join.
    # Neither the available space nor the cost of rebuilding can improve.
    var repeated = n.a == n.b and len(outer) == _MAX_RECIPE_STAGES and len(inner) == _MAX_RECIPE_STAGES
    if not left:
        return repeated
    var mark = len(ast.nodes)
    var phrase = inner[right - 1]
    for k in range(right - 2, -1, -1):
        phrase = _composed(ast, inner[k], phrase)
    for k in range(left):
        phrase = _composed(ast, outer[k], phrase)
    var before = _outside(ast, n.a, True, left)
    var after = _outside(ast, n.b, False, right)
    if before:
        n.a = before
        n.b = _composed(ast, phrase, after) if after else phrase
    else:
        n.a = phrase
        n.b = after
    if len(ast.nodes) > limit:
        # Only the new suffix changed. Keep the original join intact.
        while len(ast.nodes) > mark:
            _ = ast.nodes.pop()
        return repeated
    ast.nodes[index] = n
    return False


def _lower(var ast: Syntax) -> Syntax:
    # Children precede parents. Introduce ordinary whole-result compositions
    # and forks only for patterns with kernels. Runtime guard misses therefore
    # execute the same generic verbs. Parsing limits apply to the source AST.
    if ast.error != "":
        return ast^
    # Cache supported-map heads for source verbs and noun applications.
    # Each application joins its already-lowered child once, including DAGs.
    var patterns = _Patterns()
    var recipe_limit = _RECIPE_NODE_FACTOR * len(ast.nodes)
    var repeat_miss = 0
    var map_heads = List[Bool](length=len(ast.nodes), fill=False)
    var numpy_heads = List[Bool](length=len(ast.nodes), fill=False)
    for i in range(len(ast.nodes)):
        var n = ast.nodes[i]
        if n.kind == Kind.COMPOSE:
            numpy_heads[i] = numpy_heads[n.a] and map_heads[n.b]
            map_heads[i] = map_heads[n.a] and map_heads[n.b]
            var known_miss = n.a == n.b and n.a == repeat_miss
            if known_miss or _group_recipe(ast, i, patterns, recipe_limit):
                repeat_miss = i
        elif n.kind == Kind.MONAD:
            map_heads[i] = map_heads[n.a]
            numpy_heads[i] = numpy_heads[n.a]
        else:
            map_heads[i] = Bool(_fold_map(ast, i))
            numpy_heads[i] = _mapped_numpy_producer(ast, i) >= 0
        if n.kind == Kind.MONAD and ast.nodes[n.b].kind in (Kind.MONAD, Kind.DYAD):
            var end = _recipe_call_end(ast, i, patterns)
            if not end and ast.nodes[n.b].kind == Kind.MONAD and _mapped_truth_kind(ast, n.a, ast.nodes[n.b].a):
                end = n.b
            if end:
                var inner = ast.nodes[end]
                var verb = _compose_calls(ast, i, end)
                ast.nodes[i] = Node(inner.kind, n.position, verb, inner.b, inner.c)
                continue
        if n.kind == Kind.DYAD and ast.nodes[n.a].kind == Kind.MINUS:
            var left = ast.nodes[n.b]
            var right = ast.nodes[n.c]
            if (
                left.kind == Kind.MONAD and right.kind == Kind.MONAD
                and ast.nodes[left.a].kind == Kind.DROP
                and ast.nodes[right.a].kind == Kind.CURTAIL
                and _same_input(ast, left.b, right.b)
            ):
                var fork = len(ast.nodes)
                ast.nodes.append(Node(Kind.FORK, n.position, left.a, n.a, right.a))
                ast.nodes[i] = Node(Kind.MONAD, n.position, fork, left.b)
        elif n.kind == Kind.MONAD and ast.nodes[n.a].kind == Kind.DIAGONAL:
            var inner = ast.nodes[n.b]
            if inner.kind == Kind.DYAD and _is_sum_product(ast, inner.a):
                var composition = _composed(ast, n.a, inner.a)
                ast.nodes[i] = Node(Kind.DYAD, n.position, composition, inner.b, inner.c)
        elif n.kind == Kind.MONAD and _mapped_numpy_consumer(ast, n.a):
            var inner = ast.nodes[n.b]
            if inner.kind == Kind.MONAD and numpy_heads[n.b]:
                var mapped = _composed(ast, n.a, inner.a)
                ast.nodes[i] = Node(Kind.MONAD, n.position, mapped, inner.b)
        elif n.kind == Kind.MONAD and (
            map_heads[n.a] or numpy_heads[n.a] or ast.nodes[n.a].kind == Kind.COMPOSE
            or _is_sum(ast, n.a) or _is_mean(ast, n.a)
        ):
            var inner = ast.nodes[n.b]
            if inner.kind == Kind.MONAD and map_heads[n.b]:
                var mapped = _composed(ast, n.a, inner.a)
                var input = ast.nodes[inner.b]
                # Leave map-only prefixes monadic so a later reduction can join.
                if not map_heads[n.a] and not numpy_heads[n.a] and input.kind == Kind.DYAD and ast.nodes[input.a].kind == Kind.MINUS:
                    var pipeline = _composed(ast, mapped, input.a)
                    ast.nodes[i] = Node(Kind.DYAD, n.position, pipeline, input.b, input.c)
                else:
                    ast.nodes[i] = Node(Kind.MONAD, n.position, mapped, inner.b)
            elif inner.kind == Kind.DYAD and _is_sum(ast, n.a) and _is_pair_mean(ast, inner.a):
                var pipeline = _composed(ast, n.a, inner.a)
                ast.nodes[i] = Node(Kind.DYAD, n.position, pipeline, inner.b, inner.c)
    return ast^


def _suffix_sum(y: Noun) -> Noun:
    var n = y.length()
    var result = List[Float64](length=n, fill=0.0)
    if n:
        result[n - 1] = y.float_values[n - 1]
        for i in range(n - 2, -1, -1):
            result[i] = y.float_values[i] + result[i + 1]
    return Noun.from_owned_float64(result^)


@always_inline
def _mapped_value[op: Int](value: Float64) -> Float64:
    # Each result rounds as it would in a materialized vector.
    comptime if op == Kind.SQUARE.code:
        return _rounded_product(value, value)
    elif op == Kind.DOUBLE.code:
        return _rounded_intermediate(value + value)
    elif op == Kind.MATCH_HALVE.code:
        return _rounded_product(value, 0.5)
    elif op == Kind.MAGNITUDE_RESIDUE.code:
        # MagnitudeResidue deliberately retains negative zero and NaN bits.
        return _rounded_intermediate(-value if value < 0.0 else value)
    else:
        comptime assert op == Kind.DIVIDE.code
        return _rounded_intermediate(_float_divide(1.0, value))


@always_inline
def _fold_atom[maps: List[Kind], subtract: Bool, scalar_rhs: Bool](
    values: List[Float64], rhs: List[Float64], scalar: Float64, index: Int,
) -> Float64:
    var value = values.unsafe_ptr()[unsafe_offset=index]
    comptime if subtract:
        comptime if scalar_rhs:
            value = _rounded_intermediate(value - scalar)
        else:
            value = _rounded_intermediate(
                value - rhs.unsafe_ptr()[unsafe_offset=index]
            )
    comptime for i in range(len(maps)):
        value = _mapped_value[maps[i].code](value)
    return value


def _fold_mapped_values[maps: List[Kind], subtract: Bool, scalar_rhs: Bool, mean: Bool](
    values: List[Float64], rhs: List[Float64], scalar: Float64,
) -> Float64:
    # Caller has checked vector shape/dtype and, for a vector RHS, equal length.
    # A nonempty right fold starts with the last mapped value, without + 0.
    var count = len(values)
    var total = Float64(0)
    if count:
        total = _fold_atom[maps, subtract, scalar_rhs](values, rhs, scalar, count - 1)
        for i in range(count - 2, -1, -1):
            total = _fold_atom[maps, subtract, scalar_rhs](values, rhs, scalar, i) + total
    comptime if mean:
        return _float_divide(total, Float64(count))
    return total


def _fold_values[maps: List[Kind], mean: Bool](values: List[Float64]) -> Float64:
    return _fold_mapped_values[maps, False, False, mean](values, values, 0.0)


def _mapped_sum[origin: Origin[mut=False], //, Op: ScalarOp](
    values: Pointer[Float64, origin], count: Int,
) -> Float64:
    if count == 0:
        return 0.0
    var total = _rounded_intermediate(Op.apply(values[unsafe_offset=count - 1]))
    for i in range(count - 2, -1, -1):
        total = _rounded_intermediate(Op.apply(values[unsafe_offset=i])) + total
    return total


def _reduce_map[maps: List[Kind], subtract: Bool, mean: Bool](x: Noun, y: Noun) -> Noun:
    comptime if not subtract:
        return Noun(_fold_values[maps, mean](x.float_values))
    else:
        if y.is_scalar():
            return Noun(_fold_mapped_values[maps, True, True, mean](
                x.float_values, x.float_values, y.float_value
            ))
        return Noun(_fold_mapped_values[maps, True, False, mean](
            x.float_values, y.float_values, 0.0
        ))


def _sum_pair_means(y: Noun) -> Noun:
    var i = y.length() - 2
    if i < 0:
        return Noun(Float64(0))
    var total = _rounded_intermediate((y.float_values[i] + y.float_values[i + 1]) / 2.0)
    for j in range(i - 1, -1, -1):
        var mean = (y.float_values[j] + y.float_values[j + 1]) / 2.0
        total = _rounded_intermediate(mean) + total
    return Noun(total)


# The same private evaluator accepts a caller's source literal and a
# static phrase from the definition table. Both are fixed at compile time.
struct _Syntax[source: StringSlice[ImmStaticOrigin], session: Bool = False]:
    comptime ast = parse(String(Self.source), Self.session)
    comptime lowered = _lower(Self.ast)
