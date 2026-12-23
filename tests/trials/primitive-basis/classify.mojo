"""Classify a trial binding before expanding the following sentences."""

from std.sys import argv
from mojj._syntax import Part, parse


def main() raises:
    var ast = parse(argv()[1], session=True)
    if ast.error:
        raise Error(ast.error)
    print(ast.part == Part.VERB)
