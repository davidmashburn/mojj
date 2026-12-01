"""Whole-noun verbs for the dense numerical operations."""
from ._syntax import Kind
from ._verb_base import Verb, WHOLE_NOUN_RANK
from .diagonal import diagonal
from .matmul import matmul
from .solve import solve
from .nouns import Noun


struct _Dense[kind: Kind](Verb):
    @staticmethod
    def monad(y: Noun) raises -> Noun:
        comptime if Self.kind == Kind.DIAGONAL:
            return diagonal(y)
        raise Error(Self.describe() + " requires two arguments")

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        comptime if Self.kind == Kind.MATMUL:
            return matmul(x, y)
        elif Self.kind == Kind.SOLVE:
            return solve(x, y)
        raise Error("diagonal requires one argument")

    @staticmethod
    def describe() -> String:
        comptime if Self.kind == Kind.MATMUL:
            return "matmul"
        elif Self.kind == Kind.SOLVE:
            return "solve"
        return "diagonal"

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK


comptime Diagonal = _Dense[Kind.DIAGONAL]
comptime Matmul = _Dense[Kind.MATMUL]
comptime Solve = _Dense[Kind.SOLVE]
