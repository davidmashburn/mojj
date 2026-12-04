"""Single-verb templates over ordinary Mojj phrases. An experimental reader."""
import ast
import subprocess
from pathlib import Path

from derive import NAME, VERB_WORDS

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]


def expand(source):
    templates, phrases = {}, {}
    for line in filter(str.strip, source.splitlines()):
        head, sep, body = line.partition(" is ")
        if not sep or not body.strip():
            raise ValueError("expected a definition")
        words = head.split()
        modifier = words[:1] == ["modifier"]
        if len(words) != (3 if modifier else 1):
            raise ValueError("expected one verb parameter")
        name = words[1] if modifier else words[0]
        if not NAME.fullmatch(name) or name in VERB_WORDS | templates.keys() | phrases.keys() | {"of", "is", "modifier"}:
            raise ValueError("invalid definition name")
        tokens = body.split()
        if modifier:
            param = words[2]
            if not NAME.fullmatch(param) or param in VERB_WORDS | {name, "of", "is", "modifier"} or param not in tokens:
                raise ValueError("expected a fresh verb parameter in the body")
            if set(tokens) - VERB_WORDS - {"of", param}:
                raise ValueError("unknown word in modifier")
            templates[name] = param, tokens
            continue
        output = []
        for token in tokens:
            if token in templates:
                if not output or output[-1] not in VERB_WORDS:
                    raise ValueError("modifier requires a single primitive verb")
                operand = output.pop()
                param, template = templates[token]
                output.append("(" + " ".join(operand if w == param else w for w in template) + ")")
            elif token in VERB_WORDS or token == "of":
                output.append(token)
            else:
                raise ValueError("unknown word")
        phrases[name] = " ".join(output)
    return phrases


def main():
    phrases = expand((HERE / "neighbors.mojj").read_text())
    baseline = (ROOT / "tests/perf/phrase-extensibility/trial.mojo").read_text()
    for name in ("area", "journey"):
        assert f'Expr["{phrases[name]}"]' in baseline
    inputs = ([1, 4, 2, 6], [6, 2, 4, 1], [-3, 2], [1, 4, 9])
    lines, expected = [], []
    for xs in inputs:
        pairs = list(zip(xs, xs[1:]))
        for name, answer in (
            ("area", sum((x+y)/2 for x, y in pairs)),
            ("journey", sum(abs(y-x) for x, y in pairs)),
            ("steps", [y-x for x, y in pairs]),
        ):
            lines.append(f'({phrases[name]}) ' + " ".join(str(float(x)).replace("-", "_") for x in xs))
            expected.append(answer)
    for name in ("area", "journey"):
        lines.append(f'({phrases[name]}) iota 1')
        expected.append(0)
    observed = subprocess.check_output([ROOT / "bin/mojj", "run", "-"], cwd=ROOT,
                                       input="\n".join(lines)+"\n", text=True)
    values = [ast.literal_eval(line) for line in observed.splitlines() if line.strip()]
    assert values == expected, (values, expected)
    print(phrases)
    print(len(values), "native results matched")


if __name__ == "__main__":
    main()
