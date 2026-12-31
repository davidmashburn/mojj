"""Whole-array and contiguous-axis reductions of total NumPy classifiers."""

from std.collections import List
from std.memory import bitcast
from ._numpy_layout import _axis
from ._axis_reductions import REDUCTIONS
from ._recipes import _recipe_index, _recipe_predicate
from ._scientific_names import scientific_name
from ._syntax import Kind, Syntax
from .nouns import Noun
from .numpy_predicates import _bool_not, _int_not, _negative, _Predicate, _test, _validate_predicate_input
from .numpy_truth import _bool_truth, _constant_truth, _lane, _reduce, _scalar, _Truth, _zero_bits


def _composed_truth_kind(ast: Syntax, index: Int) -> Optional[Int]:
    # The caller evaluates this at compile time. Pass the tree as data to
    # avoid specializing a separate function on every complete syntax tree.
    var node = ast.nodes[index]
    if node.kind == Kind.COMPOSE:
        return _mapped_truth_kind(ast, node.a, node.b)
    return None


def _mapped_truth_kind(ast: Syntax, outer: Int, inner: Int) -> Optional[Int]:
    var consumer = ast.nodes[outer]
    if (consumer.kind in (Kind.SCIENTIFIC_REDUCTION, Kind.NUMPY_SUM)
        and (ast.nodes[inner].kind == Kind.SCIENTIFIC_PREDICATE
             or _recipe_predicate(_recipe_index(ast, inner)) >= 0)):
        # Summing a Boolean classifier widens each result to 0 or 1.
        if consumer.kind == Kind.NUMPY_SUM:
            return _Truth.COUNT
        var name = scientific_name(ast.name_at(consumer.position))
        comptime for i in range(len(REDUCTIONS)):
            comptime entry = REDUCTIONS[i]
            if name == entry.word:
                return entry.truth_kind
    return None


def _can_count_mask_axis(y: Noun) -> Bool:
    # Empty Bool arrays can have strides that fit Bool but not Int64.
    # Keep the written sum's exact result-size diagnostic in that case.
    return not (y.is_bool() and y.length() == 0)


def _supports_truth_axis[predicate: Int](y: Noun, axis: Int) -> Bool:
    # Constant classifiers need only the output shape. Reading through a wide
    # stride can cost more than materializing and reducing a contiguous Bool mask.
    if y.rank <= 1:
        return True
    if predicate != _Predicate.LOGICAL_NOT and (
        y.is_bool() or (y.is_int() and predicate != _Predicate.SIGN)
    ):
        return True
    var selected = axis if axis >= 0 else y.rank + axis
    if selected < 0 or selected >= y.rank or len(y._dimensions) != y.rank:
        return False
    for i in range(selected + 1, y.rank):
        if y._dimensions[i] != 1:
            return False
    return True


def _fold[
    kind: Int, T: ImplicitlyCopyable & Deinitable, test: def(T) thin -> Bool,
    axis: Optional[Int],
](
    y: Noun, scalar: T, data: List[T],
) raises -> Noun:
    comptime if axis:
        return _reduce[kind, T, test](y, scalar, data, axis, False)
    if y.is_scalar():
        return _scalar[kind](Int(test(scalar)))
    return _scalar[kind](_lane[kind, T, test](data, 0, len(data), 1))


def _mapped_numpy_truth[predicate: Int, kind: Int, axis: Optional[Int] = None](y: Noun) raises -> Noun:
    """Evaluate a truth reduction after checking the classifier input."""
    comptime assert predicate == _Predicate.FINITE or predicate == _Predicate.INFINITE or (
        predicate == _Predicate.NAN or predicate == _Predicate.SIGN
        or predicate == _Predicate.POSITIVE_INFINITY or predicate == _Predicate.NEGATIVE_INFINITY
        or predicate == _Predicate.LOGICAL_NOT
    ), "expected a total NumPy classifier"
    comptime assert kind == _Truth.COUNT or kind == _Truth.ANY or kind == _Truth.ALL, (
        "expected a NumPy truth reduction"
    )
    # A valid producer shape also fits its Bool intermediate.
    _validate_predicate_input(y)
    if y.is_float64():
        comptime if predicate == _Predicate.LOGICAL_NOT:
            if y.is_scalar():
                # As in _classify, keep signaling NaNs out of a float comparison.
                comptime if axis:
                    _ = _axis(1, axis.value())
                return _scalar[kind](Int(_zero_bits(bitcast[DType.uint64](y.float_value))))
        return _fold[kind, Float64, _test[predicate], axis](y, y.float_value, y.float_values)
    comptime if predicate == _Predicate.SIGN:
        if y.is_int():
            return _fold[kind, Int, _negative, axis](y, y.int_value, y.int_values)
    comptime if predicate == _Predicate.LOGICAL_NOT:
        if y.is_int():
            return _fold[kind, Int, _int_not, axis](y, y.int_value, y.int_values)
        return _fold[kind, Bool, _bool_not, axis](y, y.bool_value, y.bool_values)
    # All remaining integer and Bool classifications are constant.
    comptime value = predicate == _Predicate.FINITE
    comptime if axis:
        # The constant reduction uses the original shape and no input buffer.
        return _reduce[kind, Bool, _bool_truth, value](y, value, y.bool_values, axis, False)
    else:
        return _scalar[kind](_constant_truth[kind, value](y.length()))
