"""List the exact scientific phrase vocabulary, independently of host symbols."""
from mojj._scientific_names import SCIENTIFIC_NAMES


def main():
    comptime for i in range(len(SCIENTIFIC_NAMES)):
        comptime entry = SCIENTIFIC_NAMES[i]
        print(entry.phrase)
