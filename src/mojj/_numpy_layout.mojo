"""Validation and layout helpers for owned NumPy kernels."""

from std.collections import List
from std.sys import size_of

from ._noun_storage import _validate_bool, _validate_float64, _validate_int64
from .nouns import Noun, VECTOR_RANK, shape_size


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


def _owned_array(var data: List[Bool], dims: List[Int]) raises -> Noun:
    var result = Noun(False)
    result.rank = VECTOR_RANK
    result.bool_values = data^
    result.set_shape(dims)
    return result^


def _axis(rank: Int, axis: Int) raises -> Int:
    if axis < -rank or axis >= rank:
        raise Error("numpy axis out of range")
    if axis < 0:
        return axis + rank
    return axis
