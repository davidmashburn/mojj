"""A scalar boundary around an ordinary symbolically derived verb tree."""
from ._verb_base import Verb, WHOLE_NOUN_RANK
from .nouns import Noun


struct ScalarDerivative[Op: Verb](Verb):
    @staticmethod
    def monad(y: Noun) raises -> Noun:
        if not y.is_scalar():
            raise Error("derivative requires a scalar argument")
        return Noun(Self.Op.monad(Noun(y.as_float())).as_float())

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        raise Error("derivative is a monadic scalar verb")

    @staticmethod
    def describe() -> String:
        return "scalar_derivative(" + Self.Op.describe() + ")"

    @staticmethod
    def monad_rank() -> Int:
        # Whole-noun dispatch retains the scalar check under composition.
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK
