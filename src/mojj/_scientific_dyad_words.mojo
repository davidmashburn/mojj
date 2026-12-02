"""Broadcasting scipy entropy dyads and their closed word tags."""
from ._verb_base import WHOLE_NOUN_RANK, Verb
from .nouns import Noun
from .numpy_arrays import numpy_arctan2, numpy_copysign, numpy_fmod, numpy_heaviside, numpy_hypot, numpy_logaddexp, numpy_maximum, numpy_minimum, numpy_nextafter, numpy_power
from .scipy_entropy import scipy_special_rel_entr, scipy_special_xlog1py, scipy_special_xlogy


@fieldwise_init
struct _DyadEntry(ImplicitlyCopyable):
    var word: StringSlice[ImmStaticOrigin]


comptime SCIENTIFIC_DYADS = List[_DyadEntry]([
    _DyadEntry("scipy_special_rel_entr"),
    _DyadEntry("scipy_special_xlog1py"),
    _DyadEntry("scipy_special_xlogy"),
    _DyadEntry("numpy_maximum"),
    _DyadEntry("numpy_minimum"),
    _DyadEntry("numpy_copysign"),
    _DyadEntry("numpy_arctan2"),
    _DyadEntry("numpy_hypot"),
    _DyadEntry("numpy_nextafter"),
    _DyadEntry("numpy_fmod"),
    _DyadEntry("numpy_heaviside"),
    _DyadEntry("numpy_logaddexp"),
    _DyadEntry("numpy_power"),
])


def dyad_index(name: String) -> Int:
    comptime for i in range(len(SCIENTIFIC_DYADS)):
        comptime entry = SCIENTIFIC_DYADS[i]
        if name == entry.word:
            return i
    return -1


struct _ScientificDyadWord[entry: _DyadEntry](Verb):
    @staticmethod
    def monad(y: Noun) raises -> Noun:
        raise Error(Self.describe() + " requires two arguments")

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        comptime if Self.entry.word == "scipy_special_rel_entr":
            return scipy_special_rel_entr(x, y)
        elif Self.entry.word == "scipy_special_xlog1py":
            return scipy_special_xlog1py(x, y)
        elif Self.entry.word == "numpy_maximum":
            return numpy_maximum(x, y)
        elif Self.entry.word == "numpy_minimum":
            return numpy_minimum(x, y)
        elif Self.entry.word == "numpy_copysign":
            return numpy_copysign(x, y)
        elif Self.entry.word == "numpy_arctan2":
            return numpy_arctan2(x, y)
        elif Self.entry.word == "numpy_hypot":
            return numpy_hypot(x, y)
        elif Self.entry.word == "numpy_nextafter":
            return numpy_nextafter(x, y)
        elif Self.entry.word == "numpy_fmod":
            return numpy_fmod(x, y)
        elif Self.entry.word == "numpy_heaviside":
            return numpy_heaviside(x, y)
        elif Self.entry.word == "numpy_logaddexp":
            return numpy_logaddexp(x, y)
        elif Self.entry.word == "numpy_power":
            return numpy_power(x, y)
        else:
            return scipy_special_xlogy(x, y)

    @staticmethod
    def describe() -> String:
        return String(Self.entry.word)

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK