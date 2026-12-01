"""Mojj words for NumPy operations with their own broadcasting and reduction rules."""

from ._syntax import Kind
from ._verb_base import Verb, WHOLE_NOUN_RANK
from .nouns import Noun
from .numpy_arrays import numpy_add, numpy_diff, numpy_sum


struct NumpyVerb[kind: Kind, has_axis: Bool = False, axis: Int = 0](Verb):
    @staticmethod
    def monad(y: Noun) raises -> Noun:
        comptime if Self.kind == Kind.NUMPY_DIFF:
            return numpy_diff(y, Self.axis if Self.has_axis else -1)
        elif Self.kind == Kind.NUMPY_SUM:
            comptime if Self.has_axis:
                return numpy_sum(y, Self.axis)
            else:
                return numpy_sum(y)
        else:
            raise Error("numpy_add requires two arguments")

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        comptime if Self.kind == Kind.NUMPY_ADD:
            return numpy_add(x, y)
        else:
            raise Error(Self.describe() + " requires one argument")

    @staticmethod
    def describe() -> String:
        var name: String
        comptime if Self.kind == Kind.NUMPY_ADD:
            name = "numpy_add"
        elif Self.kind == Kind.NUMPY_DIFF:
            name = "numpy_diff"
        else:
            name = "numpy_sum"
        comptime if Self.has_axis:
            name += " axis " + String(Self.axis).replace("-", "_")
        return name^

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK
