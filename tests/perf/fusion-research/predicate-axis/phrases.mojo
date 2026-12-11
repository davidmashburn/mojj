"""Compare a signed-axis expression with separately evaluated public words."""

from mojj import Expr, Noun
from mojj.numpy_predicates import _Predicate
from mojj.numpy_truth import _Truth


def composed[
    producer: StringLiteral, consumer: StringLiteral, axis: StringLiteral, fused: Bool
](y: Noun) raises -> Noun:
    comptime if fused:
        return Expr[consumer + " axis " + axis + " of " + producer].monad(y)
    else:
        var mask = Expr[producer].monad(y)
        return Expr[consumer + " axis " + axis].monad(mask)


def reduce[producer: StringLiteral, kind: Int, axis: StringLiteral, fused: Bool](y: Noun) raises -> Noun:
    comptime if kind == _Truth.ANY:
        return composed[producer, "numpy.any", axis, fused](y)
    elif kind == _Truth.ALL:
        return composed[producer, "numpy.all", axis, fused](y)
    else:
        return composed[producer, "numpy.count_nonzero", axis, fused](y)


def phrase[predicate: Int, kind: Int, axis: StringLiteral, fused: Bool](y: Noun) raises -> Noun:
    comptime if predicate == _Predicate.FINITE:
        return reduce["numpy.isfinite", kind, axis, fused](y)
    elif predicate == _Predicate.INFINITE:
        return reduce["numpy.isinf", kind, axis, fused](y)
    elif predicate == _Predicate.NAN:
        return reduce["numpy.isnan", kind, axis, fused](y)
    else:
        return reduce["numpy.signbit", kind, axis, fused](y)
