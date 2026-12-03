"""Fold a total Float64 scalar map over aligned adjacent pairs."""
from ._float64 import _rounded_intermediate
from ._optimizer import _is_sum
from ._syntax import Kind, Syntax
from .nouns import Noun
from .verbs import Plus, Verb


def _adjacent_terms(ast: Syntax, index: Int) -> List[Int]:
    var node = ast.nodes[index]
    if node.kind != Kind.COMPOSE:
        return []
    var outer = ast.nodes[node.a]
    var inner = ast.nodes[node.b]
    var transform: Int
    var fork: Int
    if outer.kind == Kind.COMPOSE and _is_sum(ast, outer.a):
        transform = outer.b
        fork = node.b
    elif _is_sum(ast, node.a) and inner.kind == Kind.COMPOSE:
        transform = inner.a
        fork = inner.b
    else:
        return []
    if ast.nodes[transform].kind not in (Kind.MATCH_HALVE, Kind.MAGNITUDE_RESIDUE):
        return []
    var neighbors = ast.nodes[fork]
    if (
        neighbors.kind != Kind.FORK or ast.nodes[neighbors.a].kind != Kind.DROP
        or ast.nodes[neighbors.c].kind != Kind.CURTAIL
    ):
        return []
    if ast.nodes[neighbors.b].kind not in (Kind.PLUS, Kind.MINUS):
        return []
    return [transform, neighbors.b]


@always_inline
def _panel[Map: Verb, Pair: Verb](right: Float64, left: Float64) raises -> Float64:
    var adjacent = Pair.float64_dyad(right, left)
    return _rounded_intermediate(Map.float64_monad(adjacent))


def _adjacent_sum[Map: Verb, Pair: Verb](y: Noun) raises -> Float64:
    var values = y.float_values.unsafe_ptr()
    var i = y.length() - 2
    var total = _panel[Map, Pair](values[unsafe_offset=i + 1], values[unsafe_offset=i])
    while i > 0:
        i -= 1
        var term = _panel[Map, Pair](values[unsafe_offset=i + 1], values[unsafe_offset=i])
        total = Plus.float64_dyad(term, total)
    return total
