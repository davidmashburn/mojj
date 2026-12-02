"""Axis-aware scientific words with whole-noun rank and a named typed kernel."""
from ._verb_base import Verb, WHOLE_NOUN_RANK
from .nouns import Noun
from .numpy_argextrema import numpy_argmax, numpy_argmin
from .numpy_extrema import numpy_nanmax, numpy_nanmin, numpy_ptp
from .numpy_reductions import numpy_nanmean, numpy_nanprod, numpy_nansum
from .numpy_truth import _Truth, numpy_all, numpy_any, numpy_count_nonzero


comptime _ReductionKernel = def(y: Noun, axis: Optional[Int], *, keepdims: Bool) raises thin -> Noun


@fieldwise_init
struct _ReductionEntry(ImplicitlyCopyable):
    var word: StringSlice[ImmStaticOrigin]
    var kernel: _ReductionKernel
    var truth_kind: Optional[Int]


comptime REDUCTIONS = List[_ReductionEntry]([
    _ReductionEntry("numpy_all", numpy_all, _Truth.ALL),
    _ReductionEntry("numpy_any", numpy_any, _Truth.ANY),
    _ReductionEntry("numpy_argmax", numpy_argmax, None),
    _ReductionEntry("numpy_argmin", numpy_argmin, None),
    _ReductionEntry("numpy_count_nonzero", numpy_count_nonzero, _Truth.COUNT),
    _ReductionEntry("numpy_nanmin", numpy_nanmin, None),
    _ReductionEntry("numpy_nanmax", numpy_nanmax, None),
    _ReductionEntry("numpy_nansum", numpy_nansum, None),
    _ReductionEntry("numpy_nanprod", numpy_nanprod, None),
    _ReductionEntry("numpy_nanmean", numpy_nanmean, None),
    _ReductionEntry("numpy_ptp", numpy_ptp, None),
])


def reduction_index(name: String) -> Int:
    comptime for i in range(len(REDUCTIONS)):
        comptime entry = REDUCTIONS[i]
        if name == entry.word:
            return i
    return -1


struct _AxisReduction[entry: _ReductionEntry, has_axis: Bool, axis: Int](Verb):
    @staticmethod
    def monad(y: Noun) raises -> Noun:
        var selected: Optional[Int] = None
        comptime if Self.has_axis:
            selected = Self.axis
        return Self.entry.kernel(y, selected, keepdims=False)

    @staticmethod
    def dyad(x: Noun, y: Noun) raises -> Noun:
        raise Error(Self.describe() + " requires one argument")

    @staticmethod
    def describe() -> String:
        var name = String(Self.entry.word)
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
