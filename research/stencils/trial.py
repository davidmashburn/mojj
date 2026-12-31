"""Check valid-window explanations against a pinned native Mojj evaluator."""
import argparse
from dataclasses import dataclass, replace
from fractions import Fraction
from itertools import product
import json
from pathlib import Path
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "index-maps"))
from native import extract, build, parse


EXAMPLE = "examples/algorithms/neighbor-measures.mojj"


def prepare(mojj, work):
    prompt = extract(mojj, work, [EXAMPLE])
    expand, attach = prompt["expand_verbs"], prompt["with_modifiers"]
    modifiers, aliases = {}, {}
    lines = (work / EXAMPLE).read_text().splitlines()
    for i, line in enumerate(lines):
        if not line:
            continue
        if line.startswith("modifier "):
            modifiers[line.split()[1]] = line
        else:
            name, rhs = line.split(" is ", 1)
            if name == "samples":
                break
            aliases[name] = expand(rhs, aliases)
    sentences = {line.split()[0]: line for line in lines[i+1:] if line}
    sentences["second"] = "(steps of steps) samples"
    sentences["cancel"] = "(steps of (plus betweenNeighbors)) samples"
    sources = {k: attach(expand(v, aliases), modifiers) for k, v in sentences.items()}
    constants = [f"comptime SAMPLES = {json.dumps(rhs)}",
                 f'comptime CANCEL = {json.dumps(sources["cancel"])}',
                 'comptime ENDPOINTS = "((behead of behead) minus (curtail of curtail)) samples"']
    results = []
    for key, phrase in sources.items():
        literal = json.dumps(phrase)
        results.append(f'compare("{key}", evaluate[{literal}, False](env), evaluate[{literal}](env))')
    template = Path(__file__).with_name("probe.mojo").read_text()
    template = template.replace("# PROGRAMS", "\n".join(constants))
    (work / "probe.mojo").write_text(template.replace("# RESULTS", "\n    ".join(results)))
    return sources, build(mojj, work)


@dataclass(frozen=True)
class Window:
    taps: tuple = (Fraction(1),)
    absolute: bool = False
    total: bool = False

    def apply(self, samples):
        out = []
        for i in range(len(samples) - len(self.taps) + 1):
            value = sum(a * samples[i + j] for j, a in enumerate(self.taps))
            out.append(abs(value) if self.absolute else value)
        return sum(out) if self.total else out


def derive(tree):
    root, nodes = tree

    def visit(i, x=None):
        kind, a, b, c, word = nodes[i]
        if kind == "NAME" and word == "samples":
            return Window()
        if kind == "MONAD":
            return visit(a, visit(b))
        if kind == "COMPOSE":
            return visit(a, visit(b, x))
        if kind == "INSERT" and nodes[a][0] == "PLUS" and not x.total:
            return replace(x, total=True)
        if x.absolute or x.total:
            raise ValueError("cannot propagate a linear window through this operation")
        if kind == "DROP":
            return Window((Fraction(0), *x.taps))
        if kind == "CURTAIL":
            return Window((*x.taps, Fraction(0)))
        if kind == "MATCH_HALVE":
            return Window(tuple(t / 2 for t in x.taps))
        if kind == "MAGNITUDE_RESIDUE":
            return replace(x, absolute=True)
        if kind == "FORK":
            left, right = visit(a, x), visit(c, x)
            if left.absolute or right.absolute or left.total or right.total:
                raise ValueError("nonlinear or reduced fork operand")
            sign = {"PLUS": 1, "MINUS": -1}[nodes[b][0]]
            return Window(tuple(l + sign*r for l, r in zip(left.taps, right.taps, strict=True)))
        raise ValueError(f"unsupported {kind}")

    return visit(root)


def verify(probe, trees):
    windows = {name: derive(steps[0][1]) for name, steps in trees.items()}
    half = Fraction(1, 2)
    assert windows == {
        "steps": Window((-1, 1)), "journey": Window((-1, 1), absolute=True, total=True),
        "area": Window((half, half), total=True), "second": Window((1, -2, 1)),
        "cancel": Window((-1, 0, 1))}
    for name, window in windows.items():
        weights = " ".join(map(str, window.taps))
        post = (" abs" if window.absolute else "") + (" sum" if window.total else "")
        print(f"{name} [{weights}]  0 <= i < max(0, n - {len(window.taps)-1}){post}")
    lines = iter(subprocess.check_output([probe], text=True).splitlines())
    samples = [(1, 4, 2, 6), (-5, -1, 5, 2, 1, 2, -5, 1)]
    for size in range(6):
        samples.extend(product((-1, 0, 1), repeat=size))
    for vector in samples:
        tag, values = next(lines).split(" ", 1)
        assert tag == "input" and tuple(json.loads(values)) == vector
        for name, window in windows.items():
            tag, values = next(lines).split(" ", 1)
            actual = json.loads(values)
            expected = window.apply(vector)
            assert tag == name and actual == expected, (name, vector, actual, expected)
    assert list(lines) == ["witness [2.0]", "endpoints [1.0]", "overflow verified"]
    print(len(samples), "inputs,", len(windows)*len(samples), "matches per native mode")
    print("Float64 2 vs 1 and Int overflow vs 0 verified")


def main():
    if not __debug__:
        raise SystemExit("This experiment requires Python assertions")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mojj", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as folder:
        work = Path(folder)
        sources, kinds = prepare(args.mojj.resolve(), work)
        programs = {name: [("result", phrase)] for name, phrase in sources.items()}
        probe = work / "probe"
        trees = parse(probe, programs, kinds)
        verify(probe, trees)


if __name__ == "__main__":
    main()
