"""Compare a public composed phrase with the two materialized public verbs."""

from mojj import Expr, Noun
from mojj.numpy_predicates import _Predicate
from mojj.numpy_truth import _Truth


def phrase[producer: StringLiteral, consumer: StringLiteral, fused: Bool](y: Noun) raises -> Noun:
    comptime if fused:
        return Expr[consumer + " of " + producer].monad(y)
    else:
        var mask = Expr[producer].monad(y)
        return Expr[consumer].monad(mask)


def reduce[producer: StringLiteral, kind: Int, fused: Bool](y: Noun) raises -> Noun:
    comptime if kind == _Truth.ANY:
        return phrase[producer, "numpy.any", fused](y)
    elif kind == _Truth.ALL:
        return phrase[producer, "numpy.all", fused](y)
    else:
        return phrase[producer, "numpy.count_nonzero", fused](y)


def evaluate[predicate: Int, kind: Int, fused: Bool](y: Noun) raises -> Noun:
    comptime if predicate == _Predicate.FINITE:
        return reduce["numpy.isfinite", kind, fused](y)
    elif predicate == _Predicate.INFINITE:
        return reduce["numpy.isinf", kind, fused](y)
    elif predicate == _Predicate.NAN:
        return reduce["numpy.isnan", kind, fused](y)
    else:
        return reduce["numpy.signbit", kind, fused](y)
