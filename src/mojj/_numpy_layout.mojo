"""Validation and layout helpers for owned Float64 NumPy kernels."""

from std.collections import List
from std.sys import size_of

from .nouns import Noun, SCALAR_RANK, VECTOR_RANK, shape_size


def _validate_float64(noun: Noun) raises:
    """Reject malformed public noun fields before any unchecked indexing."""
    if not noun.is_float64():
        raise Error("numpy kernels require Float64 nouns")
    if noun.rank < SCALAR_RANK:
        raise Error("malformed Float64 noun rank")
    if len(noun.int_values) != 0 or len(noun.bool_values) != 0:
        raise Error("malformed Float64 noun storage")
    if noun.rank <= VECTOR_RANK:
        if len(noun._dimensions) != 0:
            raise Error("malformed Float64 noun shape")
        if noun.is_scalar() and len(noun.float_values) != 0:
            raise Error("malformed Float64 noun storage")
        return
    if len(noun._dimensions) != noun.rank:
        raise Error("malformed Float64 noun shape")
    if shape_size(noun._dimensions) != len(noun.float_values):
        raise Error("malformed Float64 noun shape")


def _output_size(dims: List[Int]) raises -> Int:
    var count = shape_size(dims)
    if count > Int.MAX // size_of[Float64]():
        raise Error("numpy result storage byte count overflows Int")
    return count


def _owned_array(var data: List[Float64], dims: List[Int]) raises -> Noun:
    var result = Noun.from_owned_float64(data^)
    result.set_shape(dims)
    return result^


def _axis(rank: Int, axis: Int) raises -> Int:
    if axis < -rank or axis >= rank:
        raise Error("numpy axis out of range")
    if axis < 0:
        return axis + rank
    return axis
