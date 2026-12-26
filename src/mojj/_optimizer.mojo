"""Lower a few whole-array idioms while retaining the original description AST."""

from std.collections import List

from ._float64 import _rounded_intermediate, _rounded_product
from ._syntax import Kind, Node, Syntax, parse
from .core import ScalarOp, Square
from .nouns import Noun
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
    return kind == Kind.SQUARE or kind == Kind.MAGNITUDE_RESIDUE or kind == Kind.DIVIDE


struct _SquareFold:
    """Precompiled vector kernels shared by equivalent monadic phrases."""
    comptime NONE = 0
    comptime SUM = 1
    comptime MEAN = 2


def _reflex_product(ast: Syntax, index: Int) -> Bool:
    var n = ast.nodes[index]
    return n.kind == Kind.REFLEX and n.bad_monad == 0 and ast.nodes[n.a].kind == Kind.TIMES


def _square_fold(ast: Syntax, index: Int) -> Int:
    # Match resolved children, never their spelling. Keep the syntax intact:
    # reflex multiplication has its own dyad, errors and derivative rules.
    var n = ast.nodes[index]
    if n.kind == Kind.COMPOSE and n.bad_monad == 0:
        if ast.nodes[n.b].kind == Kind.SQUARE or _reflex_product(ast, n.b):
            if _is_sum(ast, n.a):
                return _SquareFold.SUM
            if _is_mean(ast, n.a):
                return _SquareFold.MEAN
    return _SquareFold.NONE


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
    ast.nodes.append(Node(Kind.COMPOSE, ast.nodes[outer].position, outer, inner))
    return index


def _lower(var ast: Syntax) -> Syntax:
    # Children precede parents. Introduce ordinary whole-result compositions
    # and forks only for patterns with kernels. Runtime guard misses therefore
    # execute the same generic verbs. Parsing limits apply to the source AST.
    if ast.error != "":
        return ast^
    for i in range(len(ast.nodes)):
        var n = ast.nodes[i]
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
        elif n.kind == Kind.MONAD and (_is_sum(ast, n.a) or _is_mean(ast, n.a)):
            var inner = ast.nodes[n.b]
            if inner.kind == Kind.MONAD and (
                _is_map(ast.nodes[inner.a].kind) or _reflex_product(ast, inner.a)
            ):
                var mapped = _composed(ast, n.a, inner.a)
                var input = ast.nodes[inner.b]
                if input.kind == Kind.DYAD and ast.nodes[input.a].kind == Kind.MINUS:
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


def _mapped[op: Int, subtract: Bool](x: Noun, y: Noun, i: Int) -> Float64:
    var value = x.float_values[i]
    comptime if subtract:
        value -= y.float_value if y.is_scalar() else y.float_values[i]
    comptime if op == Kind.SQUARE.code:
        return _rounded_product(value, value)
    elif op == Kind.DIVIDE.code:
        return _float_divide(1.0, value)
    else:
        # Match MagnitudeResidue, including its handling of negative zero.
        return -value if value < 0.0 else value


def _mapped_sum[origin: Origin[mut=False], //, Op: ScalarOp](
    values: Pointer[Float64, origin], count: Int,
) -> Float64:
    if count == 0:
        return 0.0
    var total = _rounded_intermediate(Op.apply(values[unsafe_offset=count - 1]))
    for i in range(count - 2, -1, -1):
        total = _rounded_intermediate(Op.apply(values[unsafe_offset=i])) + total
    return total


def _square_reduction[mean: Bool](values: List[Float64]) -> Float64:
    var total = _mapped_sum[Square](values.unsafe_ptr(), len(values))
    comptime if mean:
        return total / Float64(len(values))
    return total


def _reduce_map[op: Int, subtract: Bool, mean: Bool](x: Noun, y: Noun) -> Noun:
    var total = Float64(0)
    comptime if op == Kind.SQUARE.code and not subtract:
        return Noun(_square_reduction[mean](x.float_values))
    else:
        var i = x.length() - 1
        if i >= 0:
            total = _mapped[op, subtract](x, y, i)
            for j in range(i - 1, -1, -1):
                total = _mapped[op, subtract](x, y, j) + total
    comptime if mean:
        return Noun(total / Float64(x.length()))
    return Noun(total)


def _sum_pair_means(y: Noun) -> Noun:
    var i = y.length() - 2
    if i < 0:
        return Noun(Float64(0))
    var total = _rounded_intermediate((y.float_values[i] + y.float_values[i + 1]) / 2.0)
    for j in range(i - 1, -1, -1):
        var mean = (y.float_values[j] + y.float_values[j + 1]) / 2.0
        total = _rounded_intermediate(mean) + total
    return Noun(total)


struct _Syntax[source: StringLiteral, session: Bool = False]:
    comptime ast = parse(String(Self.source), Self.session)
    comptime lowered = _lower(Self.ast)
