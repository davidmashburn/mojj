"""Read native parser measurements for each supplied source, including failures."""
from std.sys import argv
from mojj._syntax import parse, Part
from mojj._session import captures_noun

def main() raises:
    var args = argv()
    for i in range(1, len(args)):
        var tree = parse(args[i], True)
        if tree.error != "":
            print(tree.error)
        else:
            var part = "verb" if tree.part == Part.VERB else "noun"
            if tree.part == Part.VERB and captures_noun(tree):
                part = "captures-name"
            print(part, len(tree.nodes) - 1, tree.nodes[tree.root].depth)
