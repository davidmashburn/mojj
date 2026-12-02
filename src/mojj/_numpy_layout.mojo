"""Validation and layout helpers for owned NumPy kernels."""

from std.collections import List
from std.sys import size_of

from .nouns import Noun, SCALAR_RANK, VECTOR_RANK, shape_size


def _validate_float64(noun: Noun) raises:
    """Reject malformed public noun fields before any unchecked indexing."""
    if not noun.is_float64():
        raise Error("numpy kernels require Float64 nouns")
    _validate_storage["Float64"](
        noun, len(noun.float_values), len(noun.int_values) != 0 or len(noun.bool_values) != 0
    )


def _validate_int64(noun: Noun) raises:
    comptime assert size_of[Int]() == size_of[Int64](), "Int64 nouns require a 64-bit Int"
    if not noun.is_int():
        raise Error("numpy kernel requires an Int64 noun")
    _validate_storage["Int64"](
        noun, len(noun.int_values), len(noun.float_values) != 0 or len(noun.bool_values) != 0
    )


def _validate_bool(y: Noun) raises:
    if not y.is_bool():
        raise Error("numpy kernel requires a Bool noun")
    _validate_storage["Bool"](y, len(y.bool_values), len(y.int_values) != 0 or len(y.float_values) != 0)


def _validate_storage[name: StringLiteral](noun: Noun, atoms: Int, foreign_storage: Bool) raises:
    if noun.rank < SCALAR_RANK:
        raise Error("malformed " + name + " noun rank")
    if foreign_storage:
        raise Error("malformed " + name + " noun storage")
    if noun.rank <= VECTOR_RANK:
        if len(noun._dimensions) != 0:
            raise Error("malformed " + name + " noun shape")
        if noun.is_scalar() and atoms != 0:
            raise Error("malformed " + name + " noun storage")
        return
    if len(noun._dimensions) != noun.rank or shape_size(noun._dimensions) != atoms:
        raise Error("malformed " + name + " noun shape")


def _numpy_shape_size[op: StringLiteral](dims: List[Int], item_bytes: Int) raises -> Int:
    """Bound the byte product of nonzero extents, including on an empty ndarray."""
    if len(dims) > 64:
        raise Error(op + " supports at most 64 dimensions")
    if item_bytes <= 0:
        raise Error("numpy dtype item size must be positive")
    var elements = 1
    var empty = False
    for extent in dims:
        if extent < 0:
            raise Error("shape axes must be nonnegative")
        if extent > (Int.MAX // item_bytes) // elements:
            raise Error(op + " shape byte count overflows Int")
        elements *= max(1, extent)
        empty = empty or extent == 0
    return 0 if empty else elements


def _output_size(dims: List[Int]) raises -> Int:
    var count = shape_size(dims)
    if count > Int.MAX // size_of[Float64]():
        raise Error("numpy result storage byte count overflows Int")
    return count


def _owned_array(var data: List[Float64], dims: List[Int]) raises -> Noun:
    var result = Noun.from_owned_float64(data^)
    result.set_shape(dims)
    return result^


def _owned_array(var data: List[Int], dims: List[Int]) raises -> Noun:
    var result = Noun(0)
    result.rank = VECTOR_RANK
    result.int_values = data^
    result.set_shape(dims)
    return result^


def _axis(rank: Int, axis: Int) raises -> Int:
    if axis < -rank or axis >= rank:
        raise Error("numpy axis out of range")
    if axis < 0:
        return axis + rank
    return axis
