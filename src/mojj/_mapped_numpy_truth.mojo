"""Whole-array reductions of the four total owned-noun NumPy classifiers."""

from std.collections import List
from ._axis_reductions import REDUCTIONS, reduction_index
from ._syntax import Kind, Syntax
from .nouns import Noun
from .numpy_predicates import _negative, _Predicate, _test, _validate_predicate_input
from .numpy_truth import _lane, _scalar, _Truth


def _composed_truth_kind[ast: Syntax, index: Int]() -> Optional[Int]:
    comptime node = ast.nodes[index]
    comptime if node.kind == Kind.COMPOSE:
        comptime consumer = ast.nodes[node.a]
        comptime if (consumer.kind == Kind.SCIENTIFIC_REDUCTION and consumer.a == 0
                     and ast.nodes[node.b].kind == Kind.SCIENTIFIC_PREDICATE):
            comptime entry = REDUCTIONS[reduction_index(ast.name_at(consumer.position))]
            return entry.truth_kind
    return None


def _fold[kind: Int, T: ImplicitlyCopyable & Deinitable, test: def(T) thin -> Bool](
    y: Noun, scalar: T, data: List[T],
) -> Noun:
    if y.is_scalar():
        return _scalar[kind](Int(test(scalar)))
    return _scalar[kind](_lane[kind, T, test](data, 0, len(data), 1))


def _mapped_numpy_truth[predicate: Int, kind: Int](y: Noun) raises -> Noun:
    """Evaluate a whole-array truth reduction of a total NumPy classifier."""
    comptime assert predicate == _Predicate.FINITE or predicate == _Predicate.INFINITE or (
        predicate == _Predicate.NAN or predicate == _Predicate.SIGN
    ), "expected a total NumPy classifier"
    comptime assert kind == _Truth.COUNT or kind == _Truth.ANY or kind == _Truth.ALL, (
        "expected a NumPy truth reduction"
    )
    # A valid producer shape also fits its Bool intermediate.
    _validate_predicate_input(y)
    if y.is_float64():
        return _fold[kind, Float64, _test[predicate]](y, y.float_value, y.float_values)
    comptime if predicate == _Predicate.SIGN:
        if y.is_int():
            return _fold[kind, Int, _negative](y, y.int_value, y.int_values)
    # All remaining integer and Bool classifications are constant.
    var n = y.length()
    comptime value = predicate == _Predicate.FINITE
    comptime if kind == _Truth.ANY:
        return Noun(value and n != 0)
    elif kind == _Truth.ALL:
        return Noun(value or n == 0)
    else:
        return Noun(n if value else 0)
