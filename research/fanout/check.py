"""Generate ordinary trains, query the pinned parser and compile a few of them."""
from pathlib import Path
import ast
import json
import subprocess
import sys


def train(arms):
    """A flat train groups forks from the right."""
    assert len(arms) >= 2
    return " append ".join([*arms[:-2], " laminate ".join(arms[-2:])])


def balanced(arms, itemize=False):
    if itemize and len(arms) == 1:
        return f"laminate of {arms[0]}"
    if not itemize and len(arms) <= 3:
        return train(arms)
    mid = len(arms) // 2
    lhs = balanced(arms[:mid], itemize)
    rhs = balanced(arms[mid:], itemize)
    return f"({lhs}) append ({rhs})"


def layers(arms):
    return balanced(arms, itemize=True)


def introduce(arms):
    # A display mockup. No new punctuation, tokenizer or parser.
    return "collect " + " ".join(a if a.startswith("(") else f"({a})" for a in arms)


def apply(verb):
    declarations, _, body = verb.rpartition("\n")
    return (declarations + "\n" if declarations else "") + f"({body}) data"


STATS = ["(minimum insert)", "sum", "(maximum insert)", "(sum of square)"]
METHODS = [train, balanced, layers]
LIMITS = {train: (17, 16), balanced: (22, 21), layers: (13, 12)}
GLYPHS = "<./,+/,>./,:(+/@:*:)"
REPORT = "modifier report f is " + train([*STATS[:-1], "f"]) + "\n(sum of square) report"


def stress(n):
    return (["right", "square", "increment"] * n)[:n]


def inspect(probe):
    sources = [GLYPHS, REPORT, introduce(STATS)]
    for method in METHODS:
        for arms in [STATS, *(stress(n) for n in range(2, 26))]:
            phrase = method(arms)
            sources.extend((phrase, apply(phrase)))
    out = subprocess.check_output([probe, *sources], text=True).splitlines()
    assert len(out) == len(sources)
    measurements = dict(zip(sources, out))
    for method in METHODS:
        stats = method(STATS)
        print(method.__name__, len(stats), measurements[stats], stats)
        for call in (False, True):
            first_error = None
            for n in range(2, 26):
                source = method(stress(n))
                if call:
                    source = apply(source)
                result = measurements[source]
                if result.startswith("noun " if call else "verb "):
                    assert first_error is None
                    accepted = (n, len(source), result)
                elif first_error is None:
                    first_error = result
            assert accepted[0] == LIMITS[method][int(call)] and first_error
            assert ("nesting" if method is train else "AST nodes") in first_error
            print("  last success", *accepted, "next failure", first_error)
    for form in (GLYPHS, REPORT, introduce(STATS)):
        print(len(form), measurements[form], repr(form))
    assert measurements[GLYPHS] == measurements[REPORT] == measurements[train(STATS)]
    assert measurements[introduce(STATS)].startswith("captures-name ")


def examples():
    for method in METHODS:
        yield method(STATS), "stats", 4
    for variant in (GLYPHS, REPORT):
        yield variant, "stats", 4
    for method, n in zip(METHODS, (16, 21, 12)):
        yield method(stress(n)), "stress", n
    yield train(["behead", "right", "square"]), "unequal", 3
    yield balanced(["behead", "right", "square", "increment"]), "mismatch", 4
    yield train(["behead", "right", "square", "increment"]), "mismatch", 4


def program():
    lines = [
        "from mojj._session import Session, evaluate",
        "from mojj.nouns import Noun",
        "",
        "def run(var x: Noun) raises:",
        "    var env = Session()",
        '    env.assign("data", x^)',
    ]
    for i, (verb, _, _) in enumerate(examples()):
        lines += [
            f'    var n{i} = evaluate[{json.dumps(apply(verb))}, False](env)',
            f'    print({i}, n{i}.dtype.describe(), n{i}.dims(), n{i}.as_ints(), sep="|")',
        ]
    lines += [
        "",
        "def main() raises:",
        "    var env = Session()",
        "    run(Noun(3))",
        '    run(evaluate["2 3 4"](env))',
        '    run(evaluate["2 3 reshape 1 2 3 4 5 6"](env))',
        '    run(evaluate["2 0 reshape 2"](env))',
    ]
    return "\n".join(lines) + "\n"


def expected(kind, count, dims, v, verb):
    if kind == "stats":
        return [4, *dims[1:]], {
            (): [3, 3, 3, 9],
            (3,): [2, 9, 4, 29],
            (2, 3): [1, 2, 3, 5, 7, 9, 4, 5, 6, 17, 29, 45],
            (2, 0): [],
        }[dims]
    arms = [v, [x*x for x in v], [x+1 for x in v]]
    if kind == "stress":
        return [count, *dims], [x for i in range(count) for x in arms[i % 3]]
    if not dims:
        if kind == "unequal":
            return [2], [3, 9]
        if verb.startswith("("):
            return [3, 2], [0, 0, 0, 0, 9, 4]
        return [3], [3, 9, 4]
    width = dims[1] if len(dims) == 2 else 1
    padded = v[width:] + [0]*width
    return [count, *dims], padded + [x for arm in arms[:count-1] for x in arm]


def check(binary):
    lines = iter(subprocess.check_output([binary], text=True).splitlines())
    for dims, v in [((), [3]), ((3,), [2, 3, 4]), ((2, 3), [1, 2, 3, 4, 5, 6]), ((2, 0), [])]:
        for i, (verb, kind, count) in enumerate(examples()):
            tag, dtype, shape, values = next(lines).split("|")
            assert (int(tag), dtype) == (i, "Int")
            actual = (ast.literal_eval(shape), ast.literal_eval(values))
            assert actual == expected(kind, count, dims, v, verb), (verb, dims, actual)
    assert next(lines, None) is None
    print("PASS: 4 inputs x 11 native evaluations, including the three application limits")


if __name__ == "__main__":
    if not __debug__:
        sys.exit("Run with assertions enabled")
    work = Path(sys.argv[1]).resolve()
    source = work / "eval.mojo"
    inspect(work / "probe")
    source.write_text(program())
    subprocess.run(["mojo", "build", "-O", "1", "-I", work / "src",
                    source, "-o", work / "eval"], check=True)
    check(work / "eval")
