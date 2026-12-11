"""List the scientific words the compiled parser can resolve."""

from mojj._axis_reductions import REDUCTIONS
from mojj._predicate_words import PREDICATES
from mojj._scientific_dyad_words import SCIENTIFIC_DYADS
from mojj._syntax import _AxisRegistry
from mojj._scientific_names import NUMPY_SUM, SCIPY_SPECIAL_ENTR
from mojj.numpy_unary import UnaryRegistry


def main():
    print(NUMPY_SUM)
    print(SCIPY_SPECIAL_ENTR)
    comptime for i in range(len(_AxisRegistry.kinds)):
        print(_AxisRegistry.kinds[i].axis_name())
    comptime for i in range(len(REDUCTIONS)):
        comptime entry = REDUCTIONS[i]
        print(entry.word)
    comptime for i in range(len(UnaryRegistry.words)):
        print(UnaryRegistry.words[i].describe())
    comptime for i in range(len(PREDICATES)):
        comptime entry = PREDICATES[i]
        print(entry.word)
    comptime for i in range(len(SCIENTIFIC_DYADS)):
        comptime entry = SCIENTIFIC_DYADS[i]
        print(entry.word)
