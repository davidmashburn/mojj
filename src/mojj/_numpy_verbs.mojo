"""Mojj words for NumPy operations with their own broadcasting and reduction rules."""

from ._syntax import Kind
from ._verb_base import Verb, WHOLE_NOUN_RANK
from .nouns import Noun
from .numpy_scans import numpy_cumprod, numpy_cumsum
from .numpy_arrays import numpy_add, numpy_diff, numpy_divide, numpy_multiply, numpy_subtract
from .numpy_reductions import numpy_mean, numpy_prod, numpy_sum


struct NumpyVerb[kind: Kind, has_axis: Bool = False, axis: Int = 0](Verb):
    @staticmethod
    def monad(y: Noun) raises -> Noun:
        comptime if Self.kind == Kind.NUMPY_DIFF:
            return numpy_diff(y, Self.axis if Self.has_axis else -1)
        elif Self.kind == Kind.NUMPY_CUMSUM:
            comptime if Self.has_axis:
                return numpy_cumsum(y, Self.axis)
            else:
                return numpy_cumsum(y)
        elif Self.kind == Kind.NUMPY_CUMPROD:
            comptime if Self.has_axis:
                return numpy_cumprod(y, Self.axis)
            else:
                return numpy_cumprod(y)
        elif Self.kind == Kind.NUMPY_MEAN:
            comptime if Self.has_axis:
                return numpy_mean(y, Self.axis)
            else:
                return numpy_mean(y)
        elif Self.kind == Kind.NUMPY_PROD:
            comptime if Self.has_axis:
                return numpy_prod(y, Self.axis)
            else:
                return numpy_prod(y)
        elif Self.kind == Kind.NUMPY_SUM:
            comptime if Self.has_axis:
                return numpy_sum(y, Self.axis)
            else:
                return numpy_sum(y)
        else:
            raise Error(Self.describe() + " requires two arguments")

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        comptime if Self.kind == Kind.NUMPY_ADD:
            return numpy_add(x, y)
        elif Self.kind == Kind.NUMPY_SUBTRACT:
            return numpy_subtract(x, y)
        elif Self.kind == Kind.NUMPY_MULTIPLY:
            return numpy_multiply(x, y)
        elif Self.kind == Kind.NUMPY_DIVIDE:
            return numpy_divide(x, y)
        else:
            raise Error(Self.describe() + " requires one argument")

    @staticmethod
    def describe() -> String:
        var name: String
        comptime if Self.kind == Kind.NUMPY_ADD:
            name = "numpy_add"
        elif Self.kind == Kind.NUMPY_SUBTRACT:
            name = "numpy_subtract"
        elif Self.kind == Kind.NUMPY_MULTIPLY:
            name = "numpy_multiply"
        elif Self.kind == Kind.NUMPY_DIVIDE:
            name = "numpy_divide"
        elif Self.kind == Kind.NUMPY_DIFF:
            name = "numpy_diff"
        elif Self.kind == Kind.NUMPY_CUMSUM:
            name = "numpy_cumsum"
        elif Self.kind == Kind.NUMPY_CUMPROD:
            name = "numpy_cumprod"
        elif Self.kind == Kind.NUMPY_MEAN:
            name = "numpy_mean"
        elif Self.kind == Kind.NUMPY_PROD:
            name = "numpy_prod"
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
