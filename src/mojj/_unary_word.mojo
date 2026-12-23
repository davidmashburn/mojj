"""Lift a scalar Float64 kernel into a shape-preserving Mojj verb."""

from ._numpy_layout import _validate_float64
from ._noun_storage import _validate_owned
from ._verb_base import ATOM_RANK, Verb
from .core import ScalarOp
from .nouns import Noun
from .verbs import _map_float64_vector


struct _UnaryWord[word: StringLiteral, Op: ScalarOp, integral_identity: Bool = False](Verb):
    @staticmethod
    def monad(y: Noun) raises -> Noun:
        comptime if Self.integral_identity:
            if not y.is_float64():
                _validate_owned(y)
                return y.copy()
        _validate_float64(y)
        if y.is_scalar():
            return Noun(Self.Op.apply(y.float_value))
        var result = _map_float64_vector[Self](y.float_values)
        if not y.is_vector():
            result.set_shape(y.dims())
        return result^

    @staticmethod
    def has_float64_monad() -> Bool:
        return True

    @staticmethod
    def float64_monad(value: Float64) -> Float64:
        return Self.Op.apply(value)

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        raise Error(Self.describe() + " requires one argument")

    @staticmethod
    def describe() -> String:
        return String(Self.word)

    @staticmethod
    def monad_rank() -> Int:
        return ATOM_RANK

    @staticmethod
    def left_rank() -> Int:
        return ATOM_RANK

    @staticmethod
    def right_rank() -> Int:
        return ATOM_RANK
