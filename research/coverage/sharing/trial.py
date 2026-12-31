"""Test one local abbreviation per call diagram. Parse without evaluation."""
from collections import Counter
from pathlib import Path
import argparse
import re
import runpy
import tempfile

replay = runpy.run_path(str(Path(__file__).resolve().parents[1] / "replay.py"))
trial = replay["trial"]
LOCALS = ("part1", "t")
NAME = re.compile(r"\b(?:sample|" + "|".join(LOCALS) + r")\b")


def decode(text, local=None):
    """Leaves are strings. Calls retain the printed label and ordered children."""
    tokens = iter(re.findall(r"«[^»]+»|\{[^}]+\}|\w+|[(),]", text))

    def read():
        label = next(tokens)
        if label in ("X", local) or label.startswith("{"):
            return label
        assert label.startswith("«") and next(tokens) == "("
        args = [read()]
        separator = next(tokens)
        if separator == ",":
            args.append(read())
            separator = next(tokens)
        assert separator == ")"
        return label, tuple(args)

    root = read()
    assert next(tokens, None) is None and render(root) == text
    return root


def render(node, native=False, replace=None, by=None):
    if node == replace:
        return by
    if isinstance(node, str):
        if native and node == "X":
            return "sample"
        if native and node.startswith("{"):
            return "(" + node[1:-1] + ")"
        return node
    label, children = node
    args = [render(child, native, replace, by) for child in children]
    if not native:
        return label + "(" + ", ".join(args) + ")"
    word = re.sub(r"^insert\[(.+)\]$", r"\1 insert", label[1:-1])
    return f"(({word}) {args[0]})" if len(args) == 1 else f"({args[0]} ({word}) {args[1]})"


def calls(node):
    if isinstance(node, tuple):
        yield node
        for child in node[1]:
            yield from calls(child)


def candidates(diagram, local):
    """Try each distinct repeated call once, in preorder. Re-read emitted text."""
    root = decode(diagram)
    assert not re.search(rf"\b{local}\b", diagram)
    yield diagram, replay["reconstruct"](diagram)
    for part, n in Counter(calls(root)).items():
        if n < 2:
            continue
        display = f"{local} is {render(part)}\n{render(root, replace=part, by=local)}"
        definition, result = display.splitlines()
        name, rhs = trial["ASSIGN"].fullmatch(definition).groups()
        body = decode(result, name)
        value = decode(rhs)
        assert render(body, replace=name, by=render(value)) == diagram
        yield display, f"{name} is {render(value, native=True)}\n{render(body, native=True)}"


def expressions(program):
    *definitions, body = program.splitlines()
    for line in definitions:
        yield trial["ASSIGN"].fullmatch(line).groups()
    yield None, body


def check(program, original, parsed):
    """Check both exact expansion and the native NAME positions in each noun."""
    env = {"sample": "sample"}
    ok = True
    for name, line in expressions(program):
        kind, *offsets = parsed[line].split()
        if kind == "error":
            assert parsed[line].endswith("expression exceeds 64 AST nodes")
            ok = False
        else:
            assert kind == "noun"
            assert sorted(map(int, offsets)) == [m.start() for m in NAME.finditer(line)]
        expanded = NAME.sub(lambda m: env[m[0]], line)
        if name is not None:
            assert name in LOCALS and name not in env
            env[name] = expanded
    assert expanded == original
    return ok


def size(text):
    return len(text.encode())


def compare(binary, diagrams, local):
    options = {d: list(candidates(d, local)) for d in diagrams}
    lines = dict.fromkeys(line for opts in options.values()
                          for _, program in opts for _, line in expressions(program))
    parsed = dict(trial["process"](binary, "class:", lines))
    assert sum(len(opts) - 1 for opts in options.values()) == 206
    totals = {}
    waste = []
    rejected = 0
    for diagram, opts in options.items():
        base = opts[0][1]
        accepted = [check(program, base, parsed) for _, program in opts]
        forced = min(range(1, len(opts)), key=lambda i: size(opts[i][0]), default=0)
        saved = forced if size(opts[forced][0]) < size(diagram) else 0
        fallback = 0 if accepted[0] else forced
        rejected += accepted[1:].count(False)
        if forced and not saved:
            assert size(opts[forced][0]) > size(diagram)
            waste.append((size(diagram), size(opts[forced][0]), opts[forced][0]))
        if not accepted[0]:
            assert fallback == saved != 0 and accepted[saved]
        if fallback and local == LOCALS[0]:
            print("recovered", diagrams[diagram])
            print("bytes", size(diagram), size(opts[saved][0]), size(base), size(opts[saved][1]))
            print(opts[saved][0])
        for mode, i in [("inline", 0), ("fallback", fallback), ("force", forced), ("shorter", saved)]:
            display, program = opts[i]
            row = totals.setdefault(mode, Counter())
            row.update(named=int(i > 0), passed=int(accepted[i]), display=size(display), replay=size(program))
    assert rejected == 19
    print(local, "of 206 alternatives rejected", rejected, "longer", len(waste))
    if waste:
        print("smallest", min(waste))
    for mode, row in totals.items():
        print(local, mode, dict(row))
    return {mode: (row["named"], row["passed"], row["display"], row["replay"])
            for mode, row in totals.items()}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mojj", type=Path)
    parser.add_argument("moxi", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as folder:
        work = Path(folder)
        probe, kinds, prompt = trial["load"](work, args.mojj.resolve(), args.moxi.resolve())
        rows, _ = trial["census"](work, prompt)
        binary = work / "probe"
        diagrams = {}
        for batch in trial["batches"](dict.fromkeys(r[3] for r in rows)):
            for tree in probe.read(binary, kinds, ["wire:" + s for s in batch]):
                label, diagram = trial["named"](tree, insert=True)
                if label in {"wiring", "nested"}:
                    assert diagram not in diagrams
                    diagrams[diagram] = tree.source[5:]
        assert len(diagrams) == 315
        inline = (0, 309, 27183, 28232)
        assert compare(binary, diagrams, LOCALS[0]) == dict(
            inline=inline, fallback=(6, 315, 26429, 27438),
            force=(83, 315, 25722, 26398), shorter=(46, 315, 25460, 26312))
        assert compare(binary, diagrams, LOCALS[1]) == dict(
            inline=inline, fallback=(6, 315, 26341, 27350),
            force=(83, 315, 24630, 25306), shorter=(83, 315, 24630, 25306))


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Enable Python assertions")
    main()
