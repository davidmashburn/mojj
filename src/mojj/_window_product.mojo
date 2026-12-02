"""Recognize an overlapping-window inner product with either kernel direction."""

from std.collections import List
from std.math import isnan
from ._verb_base import Verb
from ._optimizer import _is_sum_product
from ._syntax import Kind, Syntax
from ._float64 import _rounded_product
from .nouns import Noun


def _atop_left(ast: Syntax, index: Int, kind: Kind) -> Bool:
    var n = ast.nodes[index]
    return (
        n.kind == Kind.ATOP and ast.nodes[n.a].kind == kind
        and ast.nodes[n.b].kind == Kind.LEFT
    )


def _is_window_product(ast: Syntax, index: Int) -> Bool:
    var n = ast.nodes[index]
    if n.kind != Kind.FORK or not _is_sum_product(ast, n.b):
        return False
    var windows = ast.nodes[n.a]
    if windows.kind != Kind.FORK:
        return False
    var prefix = ast.nodes[windows.b]
    return (
        _atop_left(ast, windows.a, Kind.TALLY)
        and prefix.kind == Kind.PREFIX and ast.nodes[prefix.a].kind == Kind.RIGHT
        and ast.nodes[windows.c].kind == Kind.RIGHT
        and (ast.nodes[n.c].kind == Kind.LEFT or _atop_left(ast, n.c, Kind.REVERSE_ROTATE))
    )


def _window_vector(x: Noun) -> Bool:
    return (
        x.is_vector() and x.is_float64() and len(x._dimensions) == 0
        and len(x.int_values) == 0 and len(x.bool_values) == 0
    )


def _window_product[Eager: Verb, reverse: Bool](kernel: Noun, signal: Noun) raises -> Noun:
    if not (_window_vector(kernel) and _window_vector(signal)):
        return Eager.dyad(kernel, signal)
    var width = len(kernel.float_values)
    if width == 0:
        return Eager.dyad(kernel, signal)
    var count = max(0, len(signal.float_values) - width + 1)
    var out = List[Float64](capacity=count)
    for start in range(count):
        # Seed with the final product, including its sign if it is zero.
        var total = _rounded_product(
            signal.float_values[start + width - 1], kernel.float_values[0 if reverse else width - 1]
        )
        for j in range(1, width):
            var product = _rounded_product(
                signal.float_values[start + width - 1 - j], kernel.float_values[j if reverse else width - 1 - j]
            )
            total = product + total
        # The eager kernels determine payload selection for competing NaNs.
        if isnan(total):
            return Eager.dyad(kernel, signal)
        out.append(total)
    return Noun.from_owned_float64(out^)
