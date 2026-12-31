"""Read only the diagram text, then compare its reconstructed noun applications."""
from collections import Counter
from pathlib import Path
import argparse
import json
import re
import runpy
import subprocess
import tempfile

trial = runpy.run_path(str(Path(__file__).with_name("trial.py")))
NATIVE = """
from std.memory import bitcast
from mojj import Expr, Noun
from mojj._session import Session, evaluate

COMPARATOR

def compare[original: StringLiteral, diagram: StringLiteral](index: Int, env: Session) raises:
    var first = Noun(0)
    var second = Noun(0)
    var left = String()
    var right = String()
    try:
        first = Expr[original].monad(env.borrow("sample"))
    except e:
        left = String(e)
    try:
        second = evaluate[diagram](env)
    except e:
        right = String(e)
    if left != right:
        print(index, "mismatch", left, "vs", right)
    elif left != "":
        print(index, "error", left)
    elif not same(first, second):
        print(index, "mismatch", first.describe(), second.describe())
    else:
        print(index, "equal")

def main() raises:
    var env = Session()
    var inputs = List[Noun]()
    inputs.append(Noun(3))
    inputs.append(Noun(List[Int]([2, -1, 0])))
    inputs.append(Noun(List[Float64]([-0.0, 2.0, 1.5, -1.0])).with_shape([2, 2]))
    inputs.append(Noun(List[Bool]([True, False, True])))
    inputs.append(Noun(List[Float64]()))
    inputs.append(Noun(List[Float64]([1.0, 2.0, 3.0, 4.0])).with_shape([2, 1, 2]))
    for q in range(len(inputs)):
        env.assign("sample", inputs[q].copy())
"""


def reconstruct(text):
    # No tree, spelling table or original expression is available here.
    pieces = re.findall(r"«[^»]+»|\{[^}]+\}|X|[(),]", text)
    assert "".join(pieces) == text.replace(", ", ",")
    tokens = iter(pieces)
    def expr():
        word = next(tokens)
        if word == "X":
            return "sample"
        if word.startswith("{"):
            return "(" + word[1:-1] + ")"
        assert word.startswith("«") and next(tokens) == "("
        name = re.sub(r"^insert\[(.+)\]$", r"\1 insert", word[1:-1])
        first = expr()
        separator = next(tokens)
        if separator == ")":
            return f"(({name}) {first})"
        assert separator == ","
        second = expr()
        assert next(tokens) == ")"
        return f"({first} ({name}) {second})"

    result = expr()
    assert next(tokens, None) is None
    return result


def native(work, mojj, cases):
    controls = (work / trial["BASIS"] / "phrase-ledger/controls.mojo").read_text()
    oracle = controls[controls.index("def same("):controls.index("def arithmetic(")]
    source = NATIVE.replace("COMPARATOR", oracle)
    for i, (original, display) in enumerate(cases):
        source += f"        compare[{json.dumps(original)}, {json.dumps(reconstruct(display))}]({i}, env)\n"
    (work / "compare.mojo").write_text(source)
    subprocess.run(["pixi", "run", "--frozen", "--no-install", "mojo", "build", "-j", "4",
                    "-I", work / "src", work / "compare.mojo", "-o", work / "compare"],
                   cwd=mojj, check=True, timeout=185)
    lines = subprocess.check_output([work / "compare"], text=True, timeout=20).splitlines()
    assert len(lines) == 6 * len(cases)
    return lines


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mojj", type=Path)
    parser.add_argument("moxi", type=Path)
    parser.add_argument("--syntax-only", action="store_true")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as folder:
        work = Path(folder)
        mojj = args.mojj.resolve()
        probe, kinds, prompt = trial["load"](work, mojj, args.moxi.resolve())
        rows, _ = trial["census"](work, prompt)
        diagrams = {}
        for batch in trial["batches"](dict.fromkeys(r[3] for r in rows)):
            for tree in probe.read(work / "probe", kinds, ["wire:" + s for s in batch]):
                label, diagram = trial["named"](tree, insert=True)
                if label in {"wiring", "nested"}:
                    diagrams[tree.source[5:]] = diagram
        assert len(diagrams) == 315
        forms = [reconstruct(d) for d in diagrams.values()]
        classified = list(trial["process"](work / "probe", "class:", forms))
        assert len(set(forms)) == 315
        assert max(map(len, forms)) == 481
        counts = Counter(part.split()[0] for _, part in classified)
        print("reconstructed", counts, flush=True)
        assert counts == {"noun": 309, "error": 6}
        for sentence, entry in classified:
            kind, *offsets = entry.split()
            if kind == "noun":
                assert offsets and all(sentence[int(i):].startswith("sample") for i in offsets)
        for original, (_, part) in zip(diagrams, classified):
            if part.startswith("error"):
                print("rejected", original, part, flush=True)
                assert part.endswith("expression exceeds 64 AST nodes")
        if args.syntax_only:
            return
        # Fixed small operations only. No data-dependent allocation sizes.
        selected = ["times reflex", "numpy.minimum bind _0.0", "0 2 1 bind transpose",
                    "(times insert) of (0 bind less)", "numpy.argsort gather right",
                    "numpy.transpose right numpy.mean", "(0 bind gather) of (1 bind take)"]
        cases = [(s, diagrams[s]) for s in selected]
        lines = native(work, mojj, cases)
        for i, (s, d) in enumerate(cases):
            print(i, s, reconstruct(d), lines[i::len(cases)])
        outcomes = Counter(line.split()[1] for line in lines)
        print(outcomes)
        assert outcomes == {"equal": 31, "error": 11}
        assert Counter(line.split(" ", 2)[2] for line in lines if " error " in line) == {
            "numpy kernels require Float64 nouns": 6,
            "transpose axes must be distinct and in range": 5,
        }


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Enable Python assertions")
    main()
