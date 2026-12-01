"""Rank-two diagonal extraction and a guarded diagonal-of-product kernel."""

from std.collections import List
from std.math import isnan
from std.sys import llvm_intrinsic

from .array_modifiers import Dot
from .nouns import Noun, shape_size
from .verbs import Insert, Plus, Times


def diagonal(y: Noun) raises -> Noun:
    """Extract a matrix's main diagonal, preserving its exact element dtype."""
    if y.rank != 2:
        raise Error("diagonal requires a rank-two noun")
    var dims = y.dims()
    if len(dims) != 2:
        raise Error("diagonal requires two shape axes")
    if shape_size(dims) != y.length():
        raise Error("diagonal shape does not match noun atom count")
    var count = min(dims[0], dims[1])
    var columns = dims[1]
    if y.is_int():
        var values = List[Int](capacity=count)
        for i in range(count):
            values.append(y.int_values[i * columns + i])
        return Noun(values)
    if y.is_float64():
        var values = List[Float64](capacity=count)
        for i in range(count):
            values.append(y.float_values[i * columns + i])
        return Noun.from_owned_float64(values^)
    var values = List[Bool](capacity=count)
    for i in range(count):
        values.append(y.bool_values[i * columns + i])
    return Noun(values)


@no_inline
def _generic_diagonal_dot(x: Noun, y: Noun) raises -> Noun:
    return diagonal(Dot[Insert[Plus], Times].dyad(x, y))


def _eligible_diagonal_dot(x: Noun, y: Noun) raises -> Bool:
    if x.rank != 2 or y.rank != 2 or not x.is_float64() or not y.is_float64():
        return False
    var rows = x._dimensions[0]
    var width = x._dimensions[1]
    var columns = y._dimensions[1]
    if rows <= 0 or width <= 0 or columns <= 0 or width != y._dimensions[0]:
        return False
    # Check the backing storage without overflowing on corrupted dimensions.
    return (
        len(x.float_values) // width == rows
        and len(x.float_values) % width == 0
        and len(y.float_values) // width == columns
        and len(y.float_values) % width == 0
    )


@always_inline
def _rounded_product(x: Float64, y: Float64) -> Float64:
    # Preserve the product's rounding even with the compiler's default
    # contract=fast mode. The arithmetic fence prevents an enclosing add from
    # contracting this multiplication into an FMA; it emits no runtime call.
    return llvm_intrinsic["llvm.arithmetic.fence", Float64](x * y)


@no_inline
def diagonal_dot(x: Noun, y: Noun) raises -> Noun:
    """Match diagonal(+/ . *) while computing only guarded Float64 diagonals.

    Unsupported inputs use the ordinary product so off-diagonal errors remain
    observable. NaN results also use it to preserve competing NaN payloads.
    """
    # Both the fast path and Dot read shape axes by rank. A corrupted rank
    # has no corresponding ordinary result and must fail before either call.
    if (
        (x.rank >= 2 and x.rank != len(x._dimensions))
        or (y.rank >= 2 and y.rank != len(y._dimensions))
    ):
        raise Error("dot operand rank does not match its shape axes")
    if not _eligible_diagonal_dot(x, y):
        return _generic_diagonal_dot(x, y)
    var rows = x.axis_length(0)
    var width = x.axis_length(1)
    var columns = y.axis_length(1)
    var output = List[Float64](capacity=min(rows, columns))
    for i in range(min(rows, columns)):
        # Insert is a right fold with no identity addition on a nonempty axis.
        var acc = _rounded_product(
            x.float_values[i * width + width - 1],
            y.float_values[(width - 1) * columns + i],
        )
        for t in reversed(range(width - 1)):
            var product = _rounded_product(
                x.float_values[i * width + t], y.float_values[t * columns + i]
            )
            acc = product + acc
        if isnan(acc):
            return _generic_diagonal_dot(x, y)
        output.append(acc)
    return Noun.from_owned_float64(output^)
