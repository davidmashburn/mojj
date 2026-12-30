"""Classify a trial binding before expanding the following sentences."""

from std.sys import argv
from mojj._recipes import _RECIPES
from mojj._syntax import Part, parse


def main() raises:
    if len(argv()) == 1:
        # The source coverage test must exercise every registered phrase.
        comptime for i in range(len(_RECIPES)):
            comptime entry = _RECIPES[i]
            print(entry.word, entry.phrase, sep="\t")
        return
    var ast = parse(argv()[1], session=True)
    if ast.error:
        raise Error(ast.error)
    print(ast.part == Part.VERB)
