"""Validate owned storage before a kernel indexes a noun's active buffer."""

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


def _validate_owned(noun: Noun) raises:
    if noun.is_int():
        _validate_int64(noun)
    elif noun.is_float64():
        _validate_float64(noun)
    else:
        _validate_bool(noun)
