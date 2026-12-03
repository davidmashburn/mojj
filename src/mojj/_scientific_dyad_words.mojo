"""Broadcasting scientific dyads in prepared opcode order."""
from ._verb_base import WHOLE_NOUN_RANK, Verb
from .nouns import Noun
from .numpy_arrays import numpy_arctan2, numpy_copysign, numpy_fmod, numpy_heaviside, numpy_hypot, numpy_logaddexp, numpy_maximum, numpy_minimum, numpy_nextafter, numpy_power
from .scipy_entropy import scipy_special_rel_entr, scipy_special_xlog1py, scipy_special_xlogy


@fieldwise_init
struct _DyadEntry(ImplicitlyCopyable):
    var word: StringSlice[ImmStaticOrigin]
    var apply: def(Noun, Noun) raises thin -> Noun


comptime SCIENTIFIC_DYADS = List[_DyadEntry]([
    _DyadEntry("scipy_special_rel_entr", scipy_special_rel_entr),
    _DyadEntry("scipy_special_xlog1py", scipy_special_xlog1py),
    _DyadEntry("scipy_special_xlogy", scipy_special_xlogy),
    _DyadEntry("numpy_maximum", numpy_maximum),
    _DyadEntry("numpy_minimum", numpy_minimum),
    _DyadEntry("numpy_copysign", numpy_copysign),
    _DyadEntry("numpy_arctan2", numpy_arctan2),
    _DyadEntry("numpy_hypot", numpy_hypot),
    _DyadEntry("numpy_nextafter", numpy_nextafter),
    _DyadEntry("numpy_fmod", numpy_fmod),
    _DyadEntry("numpy_heaviside", numpy_heaviside),
    _DyadEntry("numpy_logaddexp", numpy_logaddexp),
    _DyadEntry("numpy_power", numpy_power),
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
        return Self.entry.apply(x, y)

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