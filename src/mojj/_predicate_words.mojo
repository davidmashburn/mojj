"""Shape-preserving Boolean scientific words and their closed classifier tags."""
from ._verb_base import ATOM_RANK, Verb
from .nouns import Noun
from .numpy_predicates import _classify, _Predicate


@fieldwise_init
struct _PredicateEntry(ImplicitlyCopyable):
    var word: StringSlice[ImmStaticOrigin]
    var classifier: Int


# Append entries: Python prepared programs store these indices.
comptime PREDICATES = List[_PredicateEntry]([
    _PredicateEntry("numpy_isfinite", _Predicate.FINITE),
    _PredicateEntry("numpy_isinf", _Predicate.INFINITE),
    _PredicateEntry("numpy_isnan", _Predicate.NAN),
    _PredicateEntry("numpy_signbit", _Predicate.SIGN),
    _PredicateEntry("numpy_isposinf", _Predicate.POSITIVE_INFINITY),
    _PredicateEntry("numpy_isneginf", _Predicate.NEGATIVE_INFINITY),
    _PredicateEntry("numpy_logical_not", _Predicate.LOGICAL_NOT),
])


def predicate_index(name: String) -> Int:
    comptime for i in range(len(PREDICATES)):
        comptime entry = PREDICATES[i]
        if name == entry.word:
            return i
    return -1


struct _PredicateWord[entry: _PredicateEntry](Verb):
    @staticmethod
    def monad(y: Noun) raises -> Noun:
        return _classify[Self.entry.classifier](y)

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        raise Error(Self.describe() + " requires one argument")

    @staticmethod
    def describe() -> String:
        return String(Self.entry.word)

    @staticmethod
    def monad_rank() -> Int:
        return ATOM_RANK

    @staticmethod
    def left_rank() -> Int:
        return ATOM_RANK

    @staticmethod
    def right_rank() -> Int:
        return ATOM_RANK
