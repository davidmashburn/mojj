"""List registered phrases that do not appear as direct parser comparisons."""
from mojj._scientific_names import SCIENTIFIC_NAMES
from mojj._syntax import _DERIVED_DEFINITIONS


def main():
    comptime for i in range(len(_DERIVED_DEFINITIONS)):
        comptime definition = _DERIVED_DEFINITIONS[i]
        print(definition.word)
    comptime for i in range(len(SCIENTIFIC_NAMES)):
        comptime entry = SCIENTIFIC_NAMES[i]
        print(entry.phrase)
